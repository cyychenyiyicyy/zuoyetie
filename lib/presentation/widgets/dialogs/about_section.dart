import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import 'app_update_card.dart';

class AboutSection extends StatelessWidget {
  const AboutSection({super.key});

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.school_outlined),
          title: Text('作业帖 · Zuoyetie'),
          subtitle: Text(
            'v${AppConstants.appVersion}  ·  yiyi (cyychenyiyicyy)',
          ),
        ),
        if (!kIsWeb) const AppUpdateCard(),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: t.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            '许可证说明：作业帖自 v2.0.0 起采用 GNU GPL-3.0 开源协议并附带《插件例外条款》（通过标准插件接口编写的插件可自由选择任意许可证或闭源，不受 GPL 传染）。'
            '历史版本（桌面端 v1.9.0 及以前、服务端 v1.2.0 及以前、安卓端 v1.1.0 及以前）永久保持 MIT 许可证不受影响。',
            style: TextStyle(
              fontSize: 12.5,
              color: t.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: 10),
        ExpansionTile(
          leading: const Icon(Icons.gavel_rounded),
          title: const Text('GNU GPL-3.0 开源协议'),
          subtitle: const Text('v2.0.0 起适用 · GNU 官方全文'),
          children: [
            FutureBuilder<String>(
              future: rootBundle.loadString('LICENSE'),
              builder: (context, snapshot) => Padding(
                padding: const EdgeInsets.all(16),
                child: SelectableText(snapshot.data ?? '正在读取协议…'),
              ),
            ),
          ],
        ),
        ExpansionTile(
          leading: const Icon(Icons.extension_outlined),
          title: const Text('插件例外条款（GPL-3.0 第 7 条）'),
          subtitle: const Text('允许第三方插件使用任意许可证或闭源分发'),
          children: [
            FutureBuilder<String>(
              future: rootBundle.loadString('PLUGIN-EXCEPTION.md'),
              builder: (context, snapshot) => Padding(
                padding: const EdgeInsets.all(16),
                child: SelectableText(snapshot.data ?? '正在读取插件例外条款…'),
              ),
            ),
          ],
        ),
        ExpansionTile(
          leading: const Icon(Icons.inventory_2_outlined),
          title: const Text('第三方依赖与非代码素材许可声明'),
          subtitle: const Text('直接与传递依赖、教材目录、图标及字体来源'),
          children: [
            FutureBuilder<String>(
              future: rootBundle.loadString('THIRD-PARTY-NOTICES.md'),
              builder: (context, snapshot) => Padding(
                padding: const EdgeInsets.all(16),
                child: SelectableText(snapshot.data ?? '正在读取声明…'),
              ),
            ),
          ],
        ),
        ListTile(
          leading: const Icon(Icons.code_rounded),
          title: const Text('开源项目与第三方许可证（完整列表）'),
          subtitle: const Text(
            'Flutter、Riverpod、cryptography、record、material_ui 等',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showLicensePage(
            context: context,
            applicationName: '作业帖',
            applicationVersion: AppConstants.appVersion,
          ),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: SelectableText('https://github.com/cyychenyiyicyy/zuoyetie'),
        ),
      ],
    );
  }
}
