import 'dart:convert';

/// The SDK emits STORE entries for portable scenes. Never allocate a full
/// untrusted DEFLATE stream in a browser without a bounded decoder.
class ZLibCodec {
  ZLibCodec({required bool raw});
  List<int> encode(List<int> input) => input;
  Converter<List<int>, List<int>> get decoder =>
      throw const FormatException('请用新版 SDK 重新打包为跨端 .ztp');
}
