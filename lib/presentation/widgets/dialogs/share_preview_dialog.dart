import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../board/subject_card.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/date_utils.dart';
import '../../../domain/entities/homework_db.dart';
import '../../common/zuoyetie_snackbar.dart';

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
      final boundary =
          _boundaryKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData == null) return;

      final location = await getSaveLocation(
        suggestedName: '作业-${widget.activeDate}.png',
        acceptedTypeGroups: const <XTypeGroup>[
          XTypeGroup(label: 'PNG 图片', extensions: <String>['png']),
        ],
      );
      if (location == null) return;

      await File(location.path)
          .writeAsBytes(byteData.buffer.asUint8List(), flush: true);
      if (mounted) {
        showZuoyetieSnackBar(
          context,
          '已导出高清分享图：${location.path}',
          icon: Icons.check_circle_outline_rounded,
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        showZuoyetieSnackBar(context, '导出 PNG 失败：$e', isError: true);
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
                              Image.asset(
                                'assets/icons/icon64.png',
                                width: 24,
                                height: 24,
                              ),
                              const SizedBox(width: 6),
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
                          for (final s in widget.db.allSubjects)
                            if (dayMap[s.id]?.isNotEmpty ?? false)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: SubjectCard(
                                  subject: s,
                                  items: dayMap[s.id]!,
                                  fontPx: 16,
                                  onTap: () {},
                                  style: widget.db.styles[s.id],
                                  bgConfig: widget.db.cardBg[s.id],
                                ),
                              ),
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
