import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../models/delivery.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_formatter.dart';

enum _CardAction { edit, delete }

/// One delivery. Tap to edit; the ⋮ menu offers Edit and Delete
/// (long-press also deletes).
class DeliveryCard extends StatelessWidget {
  const DeliveryCard({
    super.key,
    required this.delivery,
    this.onEdit,
    this.onDelete,
    this.showDate = true,
  });

  final Delivery delivery;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  /// When false only the time is shown (e.g. inside a day group).
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final when = showDate
        ? DateFormatter.dateTime(delivery.date)
        : DateFormatter.time(delivery.date);
    final notes = delivery.notes;
    final hasMenu = onEdit != null || onDelete != null;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        onTap: onEdit,
        onLongPress: onDelete,
        contentPadding:
            EdgeInsetsDirectional.only(start: 16, end: hasMenu ? 4 : 16),
        leading: const Icon(Icons.local_shipping_outlined),
        title: Text(delivery.location,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          notes == null ? when : '$when · $notes',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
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
            if (hasMenu)
              PopupMenuButton<_CardAction>(
                tooltip: 'Edit or delete',
                icon: const Icon(Icons.more_vert),
                onSelected: (action) => switch (action) {
                  _CardAction.edit => onEdit?.call(),
                  _CardAction.delete => onDelete?.call(),
                },
                itemBuilder: (context) => [
                  if (onEdit != null)
                    const PopupMenuItem(
                      value: _CardAction.edit,
                      child: ListTile(
                        leading: Icon(Icons.edit_outlined),
                        title: Text('Edit'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  if (onDelete != null)
                    PopupMenuItem(
                      value: _CardAction.delete,
                      child: ListTile(
                        leading: Icon(Icons.delete_outline,
                            color: theme.colorScheme.error),
                        title: Text('Delete',
                            style: TextStyle(color: theme.colorScheme.error)),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Asks for confirmation, then deletes, offering Undo. Returns true if
/// deleted.
Future<bool> confirmAndDeleteDelivery(
    BuildContext context, Delivery delivery) async {
  final repository = AppScope.of(context).repository;
  final messenger = ScaffoldMessenger.of(context);
  final scheme = Theme.of(context).colorScheme;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: Icon(Icons.delete_outline, color: scheme.error),
      title: const Text('Delete this delivery?'),
      content: Text(
        '${delivery.location}\n'
        'Amount ${CurrencyFormatter.format(delivery.deliveryAmount)} + '
        'fee ${CurrencyFormatter.format(delivery.deliveryFee)} = '
        '${CurrencyFormatter.format(delivery.total)}\n'
        'Recorded ${DateFormatter.dateTime(delivery.date)}',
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
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Delete failed: $e')));
    return false;
  }

  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Text('Deleted ${delivery.location}'),
    duration: const Duration(seconds: 6),
    persist: false,
    action: SnackBarAction(
      label: 'Undo',
      onPressed: () async {
        try {
          await repository.restore(delivery);
        } catch (e) {
          messenger.showSnackBar(SnackBar(content: Text('Undo failed: $e')));
        }
      },
    ),
  ));
  return true;
}
