import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models/delivery.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_formatter.dart';

class DeliveryCard extends StatelessWidget {
  const DeliveryCard({
    super.key,
    required this.delivery,
    this.onTap,
    this.onLongPress,
    this.showDate = true,
  });

  final Delivery delivery;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// When false only the time is shown (e.g. inside a day group).
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final when = showDate
        ? DateFormatter.dateTime(delivery.date)
        : DateFormatter.time(delivery.date);
    final notes = delivery.notes;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        onTap: onTap,
        onLongPress: onLongPress,
        leading: const Icon(Icons.local_shipping_outlined),
        title: Text(delivery.location,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          notes == null ? when : '$when · $notes',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              CurrencyFormatter.format(delivery.total),
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            Text(
              '${CurrencyFormatter.format(delivery.deliveryAmount)} + '
              '${CurrencyFormatter.format(delivery.deliveryFee)} fee',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for confirmation, then deletes. Returns true if deleted.
Future<bool> confirmAndDeleteDelivery(
    BuildContext context, Delivery delivery) async {
  final repository = AppScope.of(context).repository;
  final messenger = ScaffoldMessenger.of(context);
  final scheme = Theme.of(context).colorScheme;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Delete delivery?'),
      content: Text(
        '${delivery.location} - ${CurrencyFormatter.format(delivery.total)}\n'
        'Recorded ${DateFormatter.dateTime(delivery.date)}\n\n'
        'This cannot be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (confirmed != true || delivery.id == null) return false;

  try {
    await repository.delete(delivery.id!);
    messenger.showSnackBar(const SnackBar(content: Text('Delivery deleted')));
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Delete failed: $e')));
    return false;
  }
}
