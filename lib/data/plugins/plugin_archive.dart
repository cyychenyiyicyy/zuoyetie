import 'dart:convert';
import 'stored_zip_web.dart' if (dart.library.io) 'dart:io' show ZLibCodec;
import 'dart:typed_data';

// Stop while inflating, before a bad directory size can cause excess allocation.
class _BoundedOutput extends ByteConversionSink {
  _BoundedOutput(this.limit);
  final int limit;
  final bytes = BytesBuilder();

  @override
  void add(List<int> chunk) {
    if (bytes.length + chunk.length > limit) {
      throw const FormatException('插件包实际解压大小超过声明值');
    }
    bytes.add(chunk);
  }

  @override
  void close() {}
}

/// Zero-dependency standard ZIP reader & writer for `.ztp` single-file
/// Zuoyetie plugin packages (modeled after ClassIsland's `.cipx` format).
///
/// Supports Stored (method 0) and Deflate (method 8), UTF-8 filenames,
/// IEEE CRC-32 verification, and strict path-traversal / zip-bomb limits.
class PluginArchive {
  const PluginArchive._();

  static const int maxArchiveBytes = 32 * 1024 * 1024;
  static const int maxEntries = 200;
  static const int maxSingleFileBytes = 10 * 1024 * 1024;
  static const int maxTotalUncompressedBytes = 30 * 1024 * 1024;

  static const int _sigLocal = 0x04034b50;
  static const int _sigCentral = 0x02014b50;
  static const int _sigEocd = 0x06054b50;

  static final List<int> _crcTable = _buildCrcTable();

  static List<int> _buildCrcTable() {
    final table = List<int>.filled(256, 0);
    for (var i = 0; i < 256; i++) {
      var c = i;
      for (var k = 0; k < 8; k++) {
        c = (c & 1) != 0 ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
      }
      table[i] = c;
    }
    return table;
  }

  static int crc32(Uint8List data) {
    var c = 0xffffffff;
    for (var i = 0; i < data.length; i++) {
      c = _crcTable[(c ^ data[i]) & 0xff] ^ (c >>> 8);
    }
    return (c ^ 0xffffffff) & 0xffffffff;
  }

  /// Returns true if [bytes] begins with the ZIP local-file or empty-archive magic.
  static bool isZipBytes(Uint8List bytes) {
    if (bytes.length < 4) return false;
    return bytes[0] == 0x50 &&
        bytes[1] == 0x4b &&
        ((bytes[2] == 0x03 && bytes[3] == 0x04) ||
            (bytes[2] == 0x05 && bytes[3] == 0x06));
  }

  /// Normalizes and validates a relative path inside a plugin archive.
  /// Returns `null` if the entry is unsafe (traversal, absolute, hidden dotfile).
  static String? sanitizeEntryPath(String rawPath) {
    var s = rawPath.replaceAll('\\', '/');
    while (s.startsWith('./')) {
      s = s.substring(2);
    }
    if (s.isEmpty || s.endsWith('/')) return null;
    if (s.startsWith('/') || RegExp(r'^[a-zA-Z]:').hasMatch(s)) return null;
    final parts = s.split('/');
    for (final seg in parts) {
      if (seg.isEmpty || seg == '.' || seg == '..') return null;
      if (seg.trim() != seg ||
          seg.endsWith('.') ||
          RegExp(r'[\x00-\x1f:<>\"|?*]').hasMatch(seg) ||
          RegExp(
            r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)',
            caseSensitive: false,
          ).hasMatch(seg)) {
        return null;
      }
    }
    return parts.join('/');
  }

  /// Extracts all regular files from a standard ZIP / `.ztp` archive.
  /// Throws [FormatException] if corrupted, unsafe, or exceeding size budgets.
  static Map<String, Uint8List> readZip(Uint8List bytes) {
    if (bytes.length < 22 || bytes.length > maxArchiveBytes) {
      throw const FormatException('插件包文件不完整');
    }
    final bd = ByteData.sublistView(bytes);

    // Locate End of Central Directory record (searching backward from end, max 64KiB comment)
    final minOffset = (bytes.length - 65557).clamp(0, bytes.length - 22);
    var eocdOffset = -1;
    for (var off = bytes.length - 22; off >= minOffset; off--) {
      if (bd.getUint32(off, Endian.little) == _sigEocd) {
        final commentLen = bd.getUint16(off + 20, Endian.little);
        if (off + 22 + commentLen == bytes.length) {
          eocdOffset = off;
          break;
        }
      }
    }
    if (eocdOffset < 0) {
      throw const FormatException('无效的 .ztp 压缩包格式（缺少目录尾）');
    }

    final entryCount = bd.getUint16(eocdOffset + 10, Endian.little);
    final cdSize = bd.getUint32(eocdOffset + 12, Endian.little);
    final cdOffset = bd.getUint32(eocdOffset + 16, Endian.little);

    if (entryCount > maxEntries) {
      throw const FormatException('插件包内文件数量超过上限（最多 200 个）');
    }
    if (cdOffset + cdSize != eocdOffset ||
        bd.getUint32(eocdOffset + 4, Endian.little) != 0 ||
        bd.getUint16(eocdOffset + 8, Endian.little) != entryCount) {
      throw const FormatException('插件包中央目录越界');
    }

    final rawCodec = ZLibCodec(raw: true);
    final out = <String, Uint8List>{};
    final names = <String>{};
    var totalUncompressed = 0;
    var cursor = cdOffset;

    for (var i = 0; i < entryCount; i++) {
      if (cursor + 46 > cdOffset + cdSize) {
        throw const FormatException('插件包目录条目截断');
      }
      if (bd.getUint32(cursor, Endian.little) != _sigCentral) {
        throw const FormatException('插件包目录签名无效');
      }
      final flags = bd.getUint16(cursor + 8, Endian.little);
      final method = bd.getUint16(cursor + 10, Endian.little);
      final expectedCrc = bd.getUint32(cursor + 16, Endian.little);
      final compSize = bd.getUint32(cursor + 20, Endian.little);
      final uncompSize = bd.getUint32(cursor + 24, Endian.little);
      final nameLen = bd.getUint16(cursor + 28, Endian.little);
      final extraLen = bd.getUint16(cursor + 30, Endian.little);
      final commentLen = bd.getUint16(cursor + 32, Endian.little);
      final localOffset = bd.getUint32(cursor + 42, Endian.little);

      final nameStart = cursor + 46;
      final nextCursor = nameStart + nameLen + extraLen + commentLen;
      if (nextCursor > cdOffset + cdSize) {
        throw const FormatException('插件包文件名越界');
      }
      final rawName = utf8.decode(
        bytes.sublist(nameStart, nameStart + nameLen),
      );
      cursor = nextCursor;

      // Skip explicit directory entries.
      if (rawName.endsWith('/')) continue;
      if ((flags & 0x1) != 0) {
        throw const FormatException('暂不支持加密的 .ztp 插件包');
      }

      final cleanPath = sanitizeEntryPath(rawName);
      if (cleanPath == null || !names.add(cleanPath.toLowerCase())) {
        throw FormatException('插件包包含非法路径：$rawName');
      }
      if (uncompSize > maxSingleFileBytes) {
        throw FormatException('插件包内文件 $cleanPath 超过 10 MB 限制');
      }
      totalUncompressed += uncompSize;
      if (totalUncompressed > maxTotalUncompressedBytes) {
        throw const FormatException('插件包解压总大小超过 30 MB 限制');
      }

      if (localOffset + 30 > bytes.length ||
          bd.getUint32(localOffset, Endian.little) != _sigLocal) {
        throw FormatException('插件包本地文件头损坏：$cleanPath');
      }
      final localNameLen = bd.getUint16(localOffset + 26, Endian.little);
      final localExtraLen = bd.getUint16(localOffset + 28, Endian.little);
      final dataStart = localOffset + 30 + localNameLen + localExtraLen;
      if (dataStart + compSize > cdOffset ||
          bd.getUint16(localOffset + 8, Endian.little) != method ||
          bd.getUint16(localOffset + 6, Endian.little) != flags ||
          utf8.decode(
                bytes.sublist(
                  localOffset + 30,
                  localOffset + 30 + localNameLen,
                ),
              ) !=
              rawName) {
        throw FormatException('插件包数据段截断：$cleanPath');
      }
      final compressed = Uint8List.sublistView(
        bytes,
        dataStart,
        dataStart + compSize,
      );

      final Uint8List decoded;
      if (method == 0) {
        decoded = compressed;
      } else if (method == 8) {
        final outBytes = _BoundedOutput(uncompSize);
        final decoder = rawCodec.decoder.startChunkedConversion(outBytes);
        decoder.add(compressed);
        decoder.close();
        decoded = outBytes.bytes.takeBytes();
      } else {
        throw FormatException('不支持的压缩方式 ($method)：$cleanPath');
      }

      if (decoded.length != uncompSize) {
        throw FormatException('插件包内文件 $cleanPath 解压大小超限');
      }
      if (crc32(decoded) != expectedCrc) {
        throw FormatException('插件包 CRC32 校验失败：$cleanPath');
      }
      out[cleanPath] = decoded;
    }

    // If archive wraps everything inside one top-level folder containing manifest.json,
    // strip that single wrapper directory automatically (just like .cipx / GitHub zips).
    if (!out.containsKey('manifest.json') && out.isNotEmpty) {
      final firstSegments = out.keys.map((k) => k.split('/').first).toSet();
      if (firstSegments.length == 1) {
        final prefix = '${firstSegments.first}/';
        if (out.containsKey('${prefix}manifest.json')) {
          final stripped = <String, Uint8List>{};
          for (final e in out.entries) {
            if (e.key.startsWith(prefix) && e.key.length > prefix.length) {
              stripped[e.key.substring(prefix.length)] = e.value;
            }
          }
          return stripped;
        }
      }
    }

    return out;
  }

  /// Packs [files] (relative paths -> bytes) into a standard ZIP / `.ztp` archive.
  static Uint8List writeZip(Map<String, Uint8List> files) {
    final rawCodec = ZLibCodec(raw: true);
    final body = BytesBuilder(copy: false);
    final central = BytesBuilder(copy: false);
    final sortedKeys = files.keys.toList()..sort();
    var entryCount = 0;
    var total = 0;
    final names = <String>{};

    for (final rawKey in sortedKeys) {
      final clean = sanitizeEntryPath(rawKey);
      if (clean == null || !names.add(clean.toLowerCase())) {
        throw const FormatException('插件文件名不安全或重复');
      }
      final data = files[rawKey]!;
      final nameBytes = Uint8List.fromList(utf8.encode(clean));
      total += data.length;
      if (entryCount >= maxEntries ||
          data.length > maxSingleFileBytes ||
          total > maxTotalUncompressedBytes ||
          nameBytes.length > 65535) {
        throw const FormatException('插件包超出导出限制');
      }
      final checksum = crc32(data);
      final deflated = Uint8List.fromList(rawCodec.encode(data));
      final useDeflate = deflated.length < data.length;
      final method = useDeflate ? 8 : 0;
      final payload = useDeflate ? deflated : data;
      final localOffset = body.length;

      // Local File Header (30 bytes + name)
      final lh = ByteData(30);
      lh.setUint32(0, _sigLocal, Endian.little);
      lh.setUint16(4, 20, Endian.little); // version needed 2.0
      lh.setUint16(6, 0x0800, Endian.little); // UTF-8 flag
      lh.setUint16(8, method, Endian.little);
      lh.setUint16(10, 0, Endian.little); // mod time
      lh.setUint16(12, 0x5821, Endian.little); // mod date
      lh.setUint32(14, checksum, Endian.little);
      lh.setUint32(18, payload.length, Endian.little);
      lh.setUint32(22, data.length, Endian.little);
      lh.setUint16(26, nameBytes.length, Endian.little);
      lh.setUint16(28, 0, Endian.little);
      body.add(lh.buffer.asUint8List());
      body.add(nameBytes);
      body.add(payload);

      // Central Directory Header (46 bytes + name)
      final ch = ByteData(46);
      ch.setUint32(0, _sigCentral, Endian.little);
      ch.setUint16(4, 20, Endian.little); // version made by
      ch.setUint16(6, 20, Endian.little); // version needed
      ch.setUint16(8, 0x0800, Endian.little); // UTF-8 flag
      ch.setUint16(10, method, Endian.little);
      ch.setUint16(12, 0, Endian.little);
      ch.setUint16(14, 0x5821, Endian.little);
      ch.setUint32(16, checksum, Endian.little);
      ch.setUint32(20, payload.length, Endian.little);
      ch.setUint32(24, data.length, Endian.little);
      ch.setUint16(28, nameBytes.length, Endian.little);
      ch.setUint16(30, 0, Endian.little);
      ch.setUint16(32, 0, Endian.little);
      ch.setUint16(34, 0, Endian.little);
      ch.setUint16(36, 0, Endian.little);
      ch.setUint32(38, 0, Endian.little);
      ch.setUint32(42, localOffset, Endian.little);
      central.add(ch.buffer.asUint8List());
      central.add(nameBytes);
      entryCount++;
    }

    final cdOffset = body.length;
    final cdBytes = central.takeBytes();
    body.add(cdBytes);

    // End of Central Directory (22 bytes)
    final eocd = ByteData(22);
    eocd.setUint32(0, _sigEocd, Endian.little);
    eocd.setUint16(4, 0, Endian.little);
    eocd.setUint16(6, 0, Endian.little);
    eocd.setUint16(8, entryCount, Endian.little);
    eocd.setUint16(10, entryCount, Endian.little);
    eocd.setUint32(12, cdBytes.length, Endian.little);
    eocd.setUint32(16, cdOffset, Endian.little);
    eocd.setUint16(20, 0, Endian.little);
    body.add(eocd.buffer.asUint8List());

    if (body.length > maxArchiveBytes) throw const FormatException('插件包过大');
    return body.takeBytes();
  }
}
