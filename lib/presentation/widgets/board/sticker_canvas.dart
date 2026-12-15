import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/constants/bubble_themes.dart';
import '../../../domain/entities/card_style.dart';

class StickerImage extends StatelessWidget {
  const StickerImage(
    this.layer, {
    super.key,
    this.opacity = 1.0,
    this.cacheSize = 320,
  });
  final CardSticker layer;
  final double opacity;
  final int? cacheSize;

  @override
  Widget build(BuildContext context) {
    final alpha = opacity < 0.999
        ? AlwaysStoppedAnimation<double>(opacity)
        : null;
    final asset = kBubbleThemeMap[layer.asset]?.stickerAsset;
    if (asset != null) {
      return Image.asset(
        asset,
        fit: BoxFit.contain,
        opacity: alpha,
        cacheWidth: cacheSize,
        filterQuality: FilterQuality.low,
        gaplessPlayback: true,
      );
    }
    if (layer.bytes == null) return const SizedBox.shrink();
    return Image.memory(
      layer.bytes!,
      fit: BoxFit.contain,
      opacity: alpha,
      cacheWidth: cacheSize,
      filterQuality: FilterQuality.low,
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
    final interactive = onSelect != null || onChange != null;
    final content = IgnorePointer(
      ignoring: !interactive,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final w = bounds.maxWidth;
          final h = bounds.maxHeight;
          return Stack(
            children: [
              for (var i = 0; i < layers.length; i++)
                if (layers[i].visible)
                  _buildLayer(i, layers[i], w, h, accent, interactive),
            ],
          );
        },
      ),
    );
    return interactive ? RepaintBoundary(child: content) : content;
  }

  Widget _buildLayer(
    int i,
    CardSticker layer,
    double w,
    double h,
    Color accent,
    bool interactive,
  ) {
    final side = math.min(w * layer.scale, h);
    final dx = w - side;
    final dy = h - side;
    final active = selected == i && onSelect != null && !layer.locked;

    Widget visual = StickerImage(layer, opacity: layer.opacity);
    if (layer.rotation.abs() > 0.01) {
      visual = Transform.rotate(
        angle: layer.rotation * math.pi / 180,
        child: visual,
      );
    }

    if (!interactive) {
      return Positioned(
        key: ValueKey('sticker-$i'),
        left: dx * layer.x,
        top: dy * layer.y,
        width: side,
        height: side,
        child: visual,
      );
    }

    return Positioned(
      key: ValueKey('sticker-$i'),
      left: dx * layer.x,
      top: dy * layer.y,
      width: side,
      height: side,
      child: IgnorePointer(
        ignoring: layer.locked,
        child: _StickerLayerItem(
          layer: layer,
          w: w,
          h: h,
          dx: dx,
          dy: dy,
          side: side,
          active: active,
          accent: accent,
          onSelect: onSelect == null ? null : () => onSelect!(i),
          onChange: onChange == null ? null : (next) => onChange!(i, next),
          visual: visual,
        ),
      ),
    );
  }
}

/// Stateful wrapper that anchors drag and resize gestures to the pointer's
/// initial global position so rapid pointer updates never lose deltas.
class _StickerLayerItem extends StatefulWidget {
  const _StickerLayerItem({
    required this.layer,
    required this.w,
    required this.h,
    required this.dx,
    required this.dy,
    required this.side,
    required this.active,
    required this.accent,
    required this.onSelect,
    required this.onChange,
    required this.visual,
  });

  final CardSticker layer;
  final double w;
  final double h;
  final double dx;
  final double dy;
  final double side;
  final bool active;
  final Color accent;
  final VoidCallback? onSelect;
  final ValueChanged<CardSticker>? onChange;
  final Widget visual;

  @override
  State<_StickerLayerItem> createState() => _StickerLayerItemState();
}

class _StickerLayerItemState extends State<_StickerLayerItem> {
  Offset? _dragStartGlobal;
  CardSticker? _dragBaseLayer;
  double _dragDx = 0;
  double _dragDy = 0;

  void _beginDrag(Offset globalPosition) {
    _dragStartGlobal = globalPosition;
    _dragBaseLayer = widget.layer;
    _dragDx = widget.dx;
    _dragDy = widget.dy;
  }

  void _clearDrag() {
    _dragStartGlobal = null;
    _dragBaseLayer = null;
  }

  @override
  Widget build(BuildContext context) {
    final handleSize = math.min(widget.side * .45, 26.0);
    final resizeSize = math.min(widget.side * .45, 22.0);
    return Stack(
      fit: StackFit.expand,
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.move,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onSelect,
            onPanStart: (e) {
              _beginDrag(e.globalPosition);
              if (!widget.active) {
                widget.onSelect?.call();
              }
            },
            onPanUpdate: (e) {
              if (_dragStartGlobal == null || _dragBaseLayer == null) {
                _beginDrag(e.globalPosition - e.delta);
              }
              final base = _dragBaseLayer!;
              final total = e.globalPosition - _dragStartGlobal!;
              final nextX = _dragDx > 0.5
                  ? base.x + total.dx / _dragDx
                  : base.x;
              final nextY = _dragDy > 0.5
                  ? base.y + total.dy / _dragDy
                  : base.y;
              widget.onChange?.call(base.move(x: nextX, y: nextY));
            },
            onPanEnd: (_) => _clearDrag(),
            onPanCancel: _clearDrag,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(7),
                border: widget.active
                    ? Border.all(color: widget.accent, width: 1.5)
                    : null,
              ),
              child: widget.visual,
            ),
          ),
        ),
        if (widget.active)
          Positioned(
            top: 0,
            right: 0,
            child: RotationHandle(
              key: const ValueKey('rotate-sticker'),
              size: handleSize,
              center: Offset(handleSize - widget.side / 2, widget.side / 2),
              degrees: widget.layer.rotation,
              onRotate: (angle) =>
                  widget.onChange?.call(widget.layer.move(rotation: angle)),
            ),
          ),
        if (widget.active)
          Positioned(
            right: 0,
            bottom: 0,
            child: _ResizeStickerHandle(
              key: const ValueKey('resize-sticker'),
              size: resizeSize,
              accent: widget.accent,
              layer: widget.layer,
              w: widget.w,
              h: widget.h,
              dx: widget.dx,
              dy: widget.dy,
              onChange: widget.onChange,
            ),
          ),
      ],
    );
  }
}

class _ResizeStickerHandle extends StatefulWidget {
  const _ResizeStickerHandle({
    super.key,
    required this.size,
    required this.accent,
    required this.layer,
    required this.w,
    required this.h,
    required this.dx,
    required this.dy,
    required this.onChange,
  });

  final double size;
  final Color accent;
  final CardSticker layer;
  final double w;
  final double h;
  final double dx;
  final double dy;
  final ValueChanged<CardSticker>? onChange;

  @override
  State<_ResizeStickerHandle> createState() => _ResizeStickerHandleState();
}

class _ResizeStickerHandleState extends State<_ResizeStickerHandle> {
  Offset? _startGlobal;
  CardSticker? _baseLayer;
  double _baseDx = 0;
  double _baseDy = 0;

  void _begin(Offset globalPosition) {
    _startGlobal = globalPosition;
    _baseLayer = widget.layer;
    _baseDx = widget.dx;
    _baseDy = widget.dy;
  }

  void _clear() {
    _startGlobal = null;
    _baseLayer = null;
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeUpLeftDownRight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (e) => _begin(e.globalPosition),
        onPanUpdate: (e) {
          if (_startGlobal == null || _baseLayer == null) {
            _begin(e.globalPosition - e.delta);
          }
          final base = _baseLayer!;
          final total = e.globalPosition - _startGlobal!;
          final next = base.move(
            scale: base.scale + (total.dx + total.dy) / math.max(1, widget.w) / 2,
          );
          final extent = math.min(widget.w * next.scale, widget.h);
          final availX = widget.w - extent;
          final availY = widget.h - extent;
          widget.onChange?.call(
            next.move(
              x: availX > 0.5 ? _baseDx * base.x / availX : base.x,
              y: availY > 0.5 ? _baseDy * base.y / availY : base.y,
            ),
          );
        },
        onPanEnd: (_) => _clear(),
        onPanCancel: _clear,
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: widget.accent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: const FittedBox(
            child: Icon(Icons.south_east_rounded, color: Colors.white),
          ),
        ),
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
  Offset? _pivot;
  double _offset = 0;
  double _angle(Offset point) => (point - _pivot!).direction * 180 / math.pi;

  void _begin(Offset globalPosition) {
    _pivot = (context.findRenderObject()! as RenderBox).localToGlobal(
      widget.center,
    );
    _offset = widget.degrees - _angle(globalPosition);
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.grab,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (event) => _begin(event.globalPosition),
      onPanUpdate: (event) {
        if (_pivot == null) _begin(event.globalPosition - event.delta);
        widget.onRotate(
          (_angle(event.globalPosition) + _offset + 180) % 360 - 180,
        );
      },
      onPanEnd: (_) => _pivot = null,
      onPanCancel: () => _pivot = null,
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
