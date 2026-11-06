import 'package:flutter/material.dart';

import 'motion.dart';

/// Like [IndexedStack] (every page keeps its state, scroll position and
/// search text) but switches pages with the Material 3 "fade through"
/// transition: the old page fades out quickly, then the new page fades in
/// while scaling up slightly.
class FadeThroughStack extends StatefulWidget {
  const FadeThroughStack({
    super.key,
    required this.index,
    required this.children,
  });

  final int index;
  final List<Widget> children;

  @override
  State<FadeThroughStack> createState() => _FadeThroughStackState();
}

class _FadeThroughStackState extends State<FadeThroughStack>
    with SingleTickerProviderStateMixin {
  static const _fadeOut = Interval(0, 0.35, curve: Curves.easeIn);
  static const _fadeIn = Interval(0.35, 1, curve: Curves.easeOut);

  late final AnimationController _controller =
      AnimationController(vsync: this, duration: Motion.medium, value: 1);
  int? _previous;

  @override
  void didUpdateWidget(FadeThroughStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _previous = oldWidget.index;
      _controller.duration = Motion.of(context, Motion.medium);
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        final animating = _controller.isAnimating;
        return Stack(
          fit: StackFit.expand,
          children: [
            for (var i = 0; i < widget.children.length; i++)
              _page(i, t, animating),
          ],
        );
      },
    );
  }

  Widget _page(int i, double t, bool animating) {
    final isCurrent = i == widget.index;
    final isOutgoing = animating && i == _previous;
    final visible = isCurrent || isOutgoing;

    var opacity = 0.0;
    var scale = 1.0;
    if (isCurrent) {
      final p = _fadeIn.transform(t);
      opacity = p;
      scale = 0.92 + 0.08 * p;
    } else if (isOutgoing) {
      opacity = 1 - _fadeOut.transform(t);
    }

    // The wrapper structure is identical for every page on every build, so
    // page state is never lost.
    return Offstage(
      offstage: !visible,
      child: TickerMode(
        enabled: visible,
        child: IgnorePointer(
          ignoring: !isCurrent,
          child: ExcludeSemantics(
            excluding: !isCurrent,
            child: Opacity(
              opacity: opacity,
              child: Transform.scale(scale: scale, child: widget.children[i]),
            ),
          ),
        ),
      ),
    );
  }
}
