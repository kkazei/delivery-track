import 'package:flutter/material.dart';

import '../utils/currency_formatter.dart';
import 'motion.dart';

/// A peso amount that counts up (or down) to its new value whenever it
/// changes. Counts up from ₱0.00 the first time it appears.
class AnimatedCurrency extends StatelessWidget {
  const AnimatedCurrency(this.centavos, {super.key, this.style});

  final int centavos;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: centavos),
      duration: Motion.of(context, Motion.long),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => Text(
        CurrencyFormatter.format(value),
        style:
            style?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        semanticsLabel: CurrencyFormatter.format(centavos),
      ),
    );
  }
}
