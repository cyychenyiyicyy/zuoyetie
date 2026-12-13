import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/constants/bubble_themes.dart';
import '../../../domain/entities/card_style.dart';

class StickerImage extends StatelessWidget {
  const StickerImage(this.layer, {super.key});
  final CardSticker layer;

  @override
  Widget build(BuildContext context) {
    final asset = kBubbleThemeMap[layer.asset]?.stickerAsset;
    if (asset != null) return Image.asset(asset, fit: BoxFit.contain);
    if (layer.bytes == null) return const SizedBox.shrink();
    return Image.memory(
      layer.bytes!,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
    );
  }
}

class StickerCanvas extends StatelessWidget {
  const StickerCanvas({
    super.key,
    required this.layers,
    this.selected,
    this.onSelect,
    this.onChange,
  });
  final List<CardSticker> layers;
  final int? selected;
  final ValueChanged<int>? onSelect;
  final void Function(int, CardSticker)? onChange;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return IgnorePointer(
      ignoring: onSelect == null,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final w = bounds.maxWidth;
          final h = bounds.maxHeight;
          Widget render(int i) {
            final layer = layers[i];
            final side = math.min(w * layer.scale, h);
            final dx = w - side;
            final dy = h - side;
            final active = selected == i && onSelect != null && !layer.locked;
            return Positioned(
              key: ValueKey('sticker-$i'),
              left: dx * layer.x,
              top: dy * layer.y,
              width: side,
              height: side,
              child: IgnorePointer(
                ignoring: layer.locked,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MouseRegion(
                      cursor: SystemMouseCursors.move,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onSelect?.call(i),
                        onPanStart: (_) => onSelect?.call(i),
                        onPanUpdate: (e) => onChange?.call(
                          i,
                          layer.move(
                            x: layer.x + e.delta.dx / math.max(1, dx),
                            y: layer.y + e.delta.dy / math.max(1, dy),
                          ),
                        ),
                        child: DecoratedBox(
                          position: DecorationPosition.foreground,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(7),
                            border: active
                                ? Border.all(color: accent, width: 1.5)
                                : null,
                          ),
                          child: Transform.rotate(
                            angle: layer.rotation * math.pi / 180,
                            child: Opacity(
                              opacity: layer.opacity,
                              child: StickerImage(layer),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (active)
                      Positioned(
                        top: 0,
                        right: 0,
                        child: RotationHandle(
                          key: const ValueKey('rotate-sticker'),
                          size: math.min(side * .45, 26),
                          center: Offset(
                            math.min(side * .45, 26) - side / 2,
                            side / 2,
                          ),
                          degrees: layer.rotation,
                          onRotate: (angle) =>
                              onChange?.call(i, layer.move(rotation: angle)),
                        ),
                      ),
                    if (active)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.resizeUpLeftDownRight,
                          child: GestureDetector(
                            key: const ValueKey('resize-sticker'),
                            onPanUpdate: (e) {
                              final next = layer.move(
                                scale:
                                    layer.scale +
                                    (e.delta.dx + e.delta.dy) / w / 2,
                              );
                              final extent = math.min(w * next.scale, h);
                              onChange?.call(
                                i,
                                next.move(
                                  x: dx * layer.x / math.max(1, w - extent),
                                  y: dy * layer.y / math.max(1, h - extent),
                                ),
                              );
                            },
                            child: Container(
                              width: math.min(side * .45, 22),
                              height: math.min(side * .45, 22),
                              decoration: BoxDecoration(
                                color: accent,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const FittedBox(
                                child: Icon(
                                  Icons.south_east_rounded,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          }

          return Stack(
            children: [
              for (var i = 0; i < layers.length; i++)
                if (layers[i].visible) render(i),
            ],
          );
        },
      ),
    );
  }
}

/// Use a stationary pivot measured in screen coordinates. The handle can
/// move during a rebuild, so local drag deltas would drift.
class RotationHandle extends StatefulWidget {
  const RotationHandle({
    super.key,
    required this.size,
    required this.center,
    required this.degrees,
    required this.onRotate,
  });
  final double size, degrees;
  final Offset center;
  final ValueChanged<double> onRotate;
  @override
  State<RotationHandle> createState() => _RotationHandleState();
}

class _RotationHandleState extends State<RotationHandle> {
  late Offset pivot;
  late double offset;
  double angle(Offset point) => (point - pivot).direction * 180 / math.pi;
  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.grab,
    child: GestureDetector(
      onPanStart: (event) {
        pivot = (context.findRenderObject()! as RenderBox).localToGlobal(
          widget.center,
        );
        offset = widget.degrees - angle(event.globalPosition);
      },
      onPanUpdate: (event) => widget.onRotate(
        (angle(event.globalPosition) + offset + 180) % 360 - 180,
      ),
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Theme.of(context).colorScheme.primary,
        ),
        child: Icon(
          Icons.rotate_right_rounded,
          color: Colors.white,
          size: widget.size * .82,
        ),
      ),
    ),
  );
}
