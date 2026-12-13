import 'package:flutter/widgets.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// Reduce-motion aware entry point for flutter_animate.
///
/// Drop-in replacement for `.animate()`: when the platform asks for reduced
/// motion ([MediaQuery.disableAnimations]), the effect chain is shown at its
/// end state without playing, so staggered fades/slides/shimmers never run.
extension ReducedMotionAnimate on Widget {
  Animate animateUnlessReduced(
    BuildContext context, {
    AnimateCallback? onPlay,
  }) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return animate(
      autoPlay: !reduce,
      value: reduce ? 1.0 : null,
      // flutter_animate asserts that onPlay is unset when autoPlay is false.
      onPlay: reduce ? null : onPlay,
    );
  }
}
