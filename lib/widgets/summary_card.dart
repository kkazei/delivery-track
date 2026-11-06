import 'package:flutter/material.dart';

import '../models/delivery.dart';
import 'animated_currency.dart';

/// Shows total collected, with delivery amounts and fees kept separate.
class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    required this.title,
    required this.totals,
    this.subtitle,
    this.emphasized = false,
  });

  final String title;
  final String? subtitle;
  final DeliveryTotals totals;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme;
    final fg = emphasized ? scheme.onPrimaryContainer : scheme.onSurface;
    final muted =
        emphasized ? scheme.onPrimaryContainer : scheme.onSurfaceVariant;

    return Card(
      color: emphasized ? scheme.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(title,
                      style: text.titleMedium
                          ?.copyWith(color: fg, fontWeight: FontWeight.w600)),
                ),
                Text(
                  '${totals.count} ${totals.count == 1 ? 'delivery' : 'deliveries'}',
                  style: text.labelLarge?.copyWith(color: muted),
                ),
              ],
            ),
            if (subtitle != null)
              Text(subtitle!, style: text.bodySmall?.copyWith(color: muted)),
            const SizedBox(height: 12),
            Text('Total collected',
                style: text.labelMedium?.copyWith(color: muted)),
            AnimatedCurrency(
              totals.total,
              style: text.headlineMedium
                  ?.copyWith(color: fg, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _Metric(
                      label: 'Delivery amount',
                      value: totals.amount,
                      color: fg,
                      labelColor: muted),
                ),
                Expanded(
                  child: _Metric(
                      label: 'Delivery fees',
                      value: totals.fee,
                      color: fg,
                      labelColor: muted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.color,
    required this.labelColor,
  });

  final String label;
  final int value;
  final Color color;
  final Color labelColor;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: text.labelMedium?.copyWith(color: labelColor)),
        AnimatedCurrency(value,
            style: text.titleMedium
                ?.copyWith(color: color, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
