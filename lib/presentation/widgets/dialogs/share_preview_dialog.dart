import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/date_utils.dart';
import '../../../domain/entities/homework_db.dart';

/// Native PNG share card preview & exporter powered by `RepaintBoundary.toImage`.
class SharePreviewDialog extends StatefulWidget {
  const SharePreviewDialog({
    super.key,
    required this.db,
    required this.activeDate,
  });

  final HomeworkDb db;
  final String activeDate;

  @override
  State<SharePreviewDialog> createState() => _SharePreviewDialogState();
}

class _SharePreviewDialogState extends State<SharePreviewDialog> {
  final GlobalKey _boundaryKey = GlobalKey();
  bool _saving = false;

  Future<void> _exportPng() async {
    setState(() => _saving = true);
    try {
      final boundary = _boundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final location = await getSaveLocation(
        suggestedName: '作业-${widget.activeDate}.png',
        acceptedTypeGroups: const <XTypeGroup>[
          XTypeGroup(label: 'PNG 图片', extensions: <String>['png']),
        ],
      );
      if (location == null) return;

      await File(location.path).writeAsBytes(
        byteData.buffer.asUint8List(),
        flush: true,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已导出高清分享图：${location.path}')),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导出 PNG 失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final dayMap = widget.db.dayMap(widget.activeDate);

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 740),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.image_rounded, color: t.primary),
                  const SizedBox(width: 8),
                  const Text(
                    '导出高清作业分享图',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: SingleChildScrollView(
                  child: RepaintBoundary(
                    key: _boundaryKey,
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: t.surface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: t.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Text(
                                '${ZuoyetieDateUtils.formatDisplay(widget.activeDate)} 作业清单',
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: t.onSurface,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                AppConstants.appName,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: t.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          for (final s in kSubjects)
                            if ((dayMap[s.id] ?? const []).isNotEmpty) ...<Widget>[
                              Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: t.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: s
                                        .accentForTheme(t.themeId)
                                        .withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      s.name,
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: s.accentForTheme(t.themeId),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    for (final item in dayMap[s.id]!)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 4),
                                        child: Text(
                                          '• ${item.book}'
                                          '${item.detail.isNotEmpty ? ' ${item.detail}' : ''}'
                                          '${item.lessonTitle.isNotEmpty && !item.detail.contains(item.lessonTitle) ? ' ${item.lessonTitle}' : ''}'
                                          '${item.due.isNotEmpty ? ' [${item.due}]' : ''}'
                                          '${item.note.isNotEmpty ? '（${item.note}）' : ''}',
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: t.onSurface,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: _saving ? null : _exportPng,
                    icon: const Icon(Icons.download_rounded),
                    label: Text(_saving ? '正在渲染...' : '保存为 PNG'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
