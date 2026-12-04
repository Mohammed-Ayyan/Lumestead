import 'package:flutter/widgets.dart';

import '../theme/lumestead_theme.dart';
import '../tokens/lumestead_motion.dart';
import '../tokens/lumestead_spacing.dart';

/// Tokenized shimmer placeholder that disables animation under Reduced Motion.
class LumesteadSkeleton extends StatefulWidget {
  const LumesteadSkeleton({
    super.key,
    this.width,
    this.height,
    this.borderRadius = LumesteadRadius.smAll,
  });

  final double? width;
  final double? height;
  final BorderRadius borderRadius;

  @override
  State<LumesteadSkeleton> createState() => _LumesteadSkeletonState();
}

class _LumesteadSkeletonState extends State<LumesteadSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: LumesteadMotion.skeletonCycle,
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = LumesteadTheme.of(context).colors;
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
