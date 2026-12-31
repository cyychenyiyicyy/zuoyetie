import 'package:material_ui/material_ui.dart';

import '../../../core/constants/bubble_themes.dart';
import '../../../core/constants/subjects.dart';
import '../../../domain/entities/card_style.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/homework_item.dart';
import '../plugins/plugin_extension_host.dart';
import 'designed_card.dart';
import '../../../core/theme/zuoyetie_tokens.dart';

/// A board can decorate the native card without changing its measurement.
class SceneCardScope extends InheritedWidget {
  const SceneCardScope({super.key, required this.decorate, required super.child});
  final Widget Function(String id, Widget child) decorate;

  @override
  bool updateShouldNotify(SceneCardScope oldWidget) => decorate != oldWidget.decorate;
}

class SubjectCard extends StatelessWidget {
  const SubjectCard({
    super.key,
    required this.subject,
    required this.items,
    required this.fontPx,
    required this.onTap,
    this.bgConfig,
    this.style,
    this.managedStyle = false,
    this.isHot = false,
    this.fitContent = false,
    this.showStickers = true,
    this.smartAvoidance = true,
    this.highlightUrgentDue = true,
  });

  final SubjectConfig subject;
  final List<HomeworkItem> items;
  final double fontPx;
  final VoidCallback onTap;
  final CardBgConfig? bgConfig;
  final CardStyle? style;
  final bool managedStyle;
  final bool isHot;
  final bool fitContent;
  final bool showStickers;
  final bool smartAvoidance;
  final bool highlightUrgentDue;

  @override
  Widget build(BuildContext context) {
    final slotVars = <String, String>{
      'subjectId': subject.id,
      'subjectName': subject.name,
      'itemCount': '${items.length}',
      'itemsText': items
          .map((e) => '${e.book} ${e.detail}'.trim())
          .where((s) => s.isNotEmpty)
          .join('；'),
    };
    final builtIn = DesignedCard(
      style: managedStyle && style != null
          ? style!
          : ZuoyetieTokens.of(context).pack
                .styleFor(subject.id, style ?? CardStyle.defaultStyle),
      subject: subject,
      items: items,
      font: fontPx,
      theme: (bgConfig?.enabled ?? false)
          ? kBubbleThemeMap[bgConfig!.theme]
          : null,
      onTap: onTap,
      hot: isHot,
      fitContent: fitContent,
      showStickers: showStickers,
      smartAvoidance: smartAvoidance,
      highlightUrgentDue: highlightUrgentDue,
    );
    final card = PluginOverrideHost(
      target: 'subjectCard',
      slotVars: slotVars,
      fallback: LayoutBuilder(
        builder: (context, constraints) {
          final header = PluginSlotHost(
            slot: 'subjectCard.header',
            slotVars: slotVars,
            padding: const EdgeInsets.only(bottom: 4),
          );
          final footer = PluginSlotHost(
            slot: 'subjectCard.footer',
            slotVars: slotVars,
            padding: const EdgeInsets.only(top: 4),
          );
          if (constraints.hasBoundedHeight) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                header,
                Expanded(child: builtIn),
                footer,
              ],
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[header, builtIn, footer],
          );
        },
      ),
    );
    return context.dependOnInheritedWidgetOfExactType<SceneCardScope>()
            ?.decorate(subject.id, card) ??
        card;
  }
}
