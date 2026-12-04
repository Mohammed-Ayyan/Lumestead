import 'package:flutter/widgets.dart';

import '../theme/pixora_theme.dart';
import '../tokens/pixora_motion.dart';
import '../tokens/pixora_spacing.dart';

/// Tokenized shimmer placeholder that disables animation under Reduced Motion.
class PixoraSkeleton extends StatefulWidget {
  const PixoraSkeleton({
    super.key,
    this.width,
    this.height,
    this.borderRadius = PixoraRadius.smAll,
  });

  final double? width;
  final double? height;
  final BorderRadius borderRadius;

  @override
  State<PixoraSkeleton> createState() => _PixoraSkeletonState();
}

class _PixoraSkeletonState extends State<PixoraSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: PixoraMotion.skeletonCycle,
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = PixoraTheme.of(context).colors;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    if (reducedMotion) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: colors.surfaceRaised,
          borderRadius: widget.borderRadius,
        ),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final color = Color.lerp(
          colors.surface,
          colors.surfaceRaised,
          _controller.value,
        )!;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: widget.borderRadius,
          ),
        );
      },
    );
  }
}
