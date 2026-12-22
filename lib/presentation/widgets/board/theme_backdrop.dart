import 'package:material_ui/material_ui.dart';

import '../../../core/theme/zuoyetie_tokens.dart';
import 'christmas_atmosphere.dart';
import 'winter_scene.dart';

class ThemeBackdrop extends StatelessWidget {
  const ThemeBackdrop({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final pack = t.pack;
    final top = pack.color('board', 'top');
    final bottom = pack.color('board', 'bottom');
    final image = pack.background;
    final snow = pack.number('board', 'snow', 0);
    final village = pack.scene == 'village';
    final winter = pack.scene == 'winter';
    if (!village &&
        !winter &&
        top == null &&
        bottom == null &&
        image == null &&
        snow == 0) {
      return child;
    }
    final layers = Stack(
      fit: StackFit.expand,
      children: [
        if (village) const WinterSky(density: 0),
        if (top != null || bottom != null)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [top ?? t.surface, bottom ?? t.surface],
              ),
            ),
          ),
        if (image != null)
          IgnorePointer(
            child: Image.memory(
              image,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              opacity: AlwaysStoppedAnimation(
                pack.number('board', 'opacity', 1),
              ),
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        if (snow > 0)
          WinterSky(
            village: false,
            density: snow,
            color: pack.color('board', 'snowColor') ?? Colors.white,
          ),
        child,
      ],
    );
    return winter ? ChristmasAtmosphereBackdrop(child: layers) : layers;
  }
}
