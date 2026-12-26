import 'dart:io';

import 'package:material_ui/material_ui.dart';
// ignore: deprecated_member_use
import 'package:window_manager/legacy.dart' show DragToResizeArea;

class PlatformResizeArea extends StatelessWidget {
  const PlatformResizeArea({
    super.key,
    required this.resizeEdgeSize,
    required this.child,
  });

  final double resizeEdgeSize;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (Platform.isAndroid || Platform.isIOS) return child;
    return DragToResizeArea(resizeEdgeSize: resizeEdgeSize, child: child);
  }
}
