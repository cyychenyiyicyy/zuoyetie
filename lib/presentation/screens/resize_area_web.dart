import 'package:material_ui/material_ui.dart';

class PlatformResizeArea extends StatelessWidget {
  const PlatformResizeArea({
    super.key,
    required this.resizeEdgeSize,
    required this.child,
  });

  final double resizeEdgeSize;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
