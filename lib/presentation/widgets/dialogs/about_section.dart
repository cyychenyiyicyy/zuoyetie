import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import 'app_update_card.dart';

Future<String> _loadBundledDoc(String fileName) async {
  for (final key in <String>[
    fileName,
    'assets/$fileName',
    'packages/zuoyetie/$fileName',
  ]) {
    try {
      final text = await rootBundle.loadString(key);
      if (text.trim().isNotEmpty) return text;
    } catch (_) {}
  }
  return '暂未找到内置文档（$fileName），可在项目仓库查看完整原文。';
}

bool get _isDesktopUpdaterPlatform =>
    !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

class AboutSection extends StatelessWidget {
  const AboutSection({super.key});

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // App Identity Banner
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: t.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: t.outlineVariant.withValues(alpha: 0.55)),
          ),
          child: Row(
            children: <Widget>[
              Image.asset('assets/icons/icon64.png', width: 44, height: 44),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          '作业帖 · Zuoyetie',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: t.onSurface,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: t.primaryContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'v${AppConstants.appVersion}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: t.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'yiyi (cyychenyiyicyy)  ·  GNU GPL-3.0 + 插件例外条款',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: t.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (_isDesktopUpdaterPlatform) ...<Widget>[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              '软件更新',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: t.onSurfaceVariant,
              ),
            ),
          ),
          const AppUpdateCard(),
        ],
        const SizedBox(height: 16),

        // Grouped License & Open Source Card
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            '开源与许可',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: t.onSurfaceVariant,
            ),
          ),
        ),
        Material(
          color: t.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: t.outlineVariant.withValues(alpha: 0.55)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Text(
                    '作业帖自 v2.0.0 起采用 GNU GPL-3.0 开源协议并附带《插件例外条款》（标准接口插件可自由选择任意许可证或闭源）；历史版本永久保持 MIT 许可证。',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: t.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                ),
                Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: t.outlineVariant.withValues(alpha: 0.35),
                ),
                ExpansionTile(
                  leading: const Icon(Icons.gavel_rounded, size: 20),
                  title: const Text(
                    'GNU GPL-3.0 开源协议',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('v2.0.0 起适用 · GNU 官方全文'),
                  children: <Widget>[
                    FutureBuilder<String>(
                      future: _loadBundledDoc('LICENSE'),
                      builder: (context, snapshot) => Padding(
                        padding: const EdgeInsets.all(16),
                        child: SelectableText(
                          snapshot.hasError
                              ? '读取协议失败，请前往开源仓库查看。'
                              : (snapshot.data ?? '正在读取协议…'),
                        ),
                      ),
                    ),
                  ],
                ),
                Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: t.outlineVariant.withValues(alpha: 0.35),
                ),
                ExpansionTile(
                  leading: const Icon(Icons.extension_outlined, size: 20),
                  title: const Text(
                    '插件例外条款（GPL-3.0 第 7 条）',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('允许第三方插件使用任意许可证或闭源分发'),
                  children: <Widget>[
                    FutureBuilder<String>(
                      future: _loadBundledDoc('PLUGIN-EXCEPTION.md'),
                      builder: (context, snapshot) => Padding(
                        padding: const EdgeInsets.all(16),
                        child: SelectableText(
                          snapshot.hasError
                              ? '读取插件例外条款失败，请前往开源仓库查看。'
                              : (snapshot.data ?? '正在读取插件例外条款…'),
                        ),
                      ),
                    ),
                  ],
                ),
                Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: t.outlineVariant.withValues(alpha: 0.35),
                ),
                ExpansionTile(
                  leading: const Icon(Icons.inventory_2_outlined, size: 20),
                  title: const Text(
                    '第三方依赖与非代码素材许可声明',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('依赖库、教材目录、贴纸、图标及字体来源'),
                  children: <Widget>[
                    FutureBuilder<String>(
                      future: _loadBundledDoc('THIRD-PARTY-NOTICES.md'),
                      builder: (context, snapshot) => Padding(
                        padding: const EdgeInsets.all(16),
                        child: SelectableText(
                          snapshot.hasError
                              ? '读取许可声明失败，请前往开源仓库查看。'
                              : (snapshot.data ?? '正在读取声明…'),
                        ),
                      ),
                    ),
                  ],
                ),
                Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: t.outlineVariant.withValues(alpha: 0.35),
                ),
                ListTile(
                  leading: const Icon(Icons.code_rounded, size: 20),
                  title: const Text(
                    '开源项目与第三方许可证（完整列表）',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Flutter、Riverpod、cryptography、record、material_ui 等',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: '作业帖',
                    applicationVersion: AppConstants.appVersion,
                  ),
                ),
                Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: t.outlineVariant.withValues(alpha: 0.35),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 10, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SelectableText(
                        'GitHub：https://github.com/cyychenyiyicyy/zuoyetie',
                        style: TextStyle(fontSize: 12.5),
                      ),
                      SizedBox(height: 3),
                      SelectableText(
                        'Gitee 镜像：https://gitee.com/x3678/zuoyetie-flutter',
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
