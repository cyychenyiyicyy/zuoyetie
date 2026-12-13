import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import 'app_update_card.dart';

class AboutSection extends StatelessWidget {
  const AboutSection({super.key});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.school_outlined),
        title: Text('作业帖 · Zuoyetie'),
        subtitle: Text('v${AppConstants.appVersion}  ·  cyychenyiyicyy'),
      ),
      if (!kIsWeb) const AppUpdateCard(),
      const SizedBox(height: 16),
      ExpansionTile(
        leading: const Icon(Icons.description_outlined),
        title: const Text('MIT 开源协议'),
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
      ListTile(
        leading: const Icon(Icons.code_rounded),
        title: const Text('开源项目与第三方许可证'),
        subtitle: const Text('Flutter、Riverpod、record、material_ui 等'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => showLicensePage(
          context: context,
          applicationName: '作业帖',
          applicationVersion: AppConstants.appVersion,
        ),
      ),
      const SelectableText('github.com/cyychenyiyicyy/zuoyetie'),
    ],
  );
}
