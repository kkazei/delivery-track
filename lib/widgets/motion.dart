import 'package:flutter/material.dart';

/// Shared animation helpers. Every animation respects the system
/// "Remove animations" accessibility setting.
class Motion {
  Motion._();

  static const short = Duration(milliseconds: 220);
  static const medium = Duration(milliseconds: 320);
  static const long = Duration(milliseconds: 600);

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  static Duration of(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;
}

/// Fades between loading, error and content states. Give each state's
/// child a different [Key] (e.g. `ValueKey('loading')`).
class FadeSwitcher extends StatelessWidget {
  const FadeSwitcher({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.medium),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: child,
    );
  }
}
