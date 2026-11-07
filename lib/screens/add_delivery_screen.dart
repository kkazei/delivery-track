import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../models/delivery.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_formatter.dart';
import '../widgets/delivery_card.dart';

/// Opens the add screen, or the edit screen when [existing] is given.
Future<void> openDeliveryEditor(BuildContext context, {Delivery? existing}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => AddDeliveryScreen(existing: existing),
    ),
  );
}

class AddDeliveryScreen extends StatefulWidget {
  const AddDeliveryScreen({super.key, this.existing});

  final Delivery? existing;

  @override
  State<AddDeliveryScreen> createState() => _AddDeliveryScreenState();
}

class _AddDeliveryScreenState extends State<AddDeliveryScreen> {
  final _formKey = GlobalKey<FormState>();
  TextEditingController? _locationController;
  late final TextEditingController _amountController;
  late final TextEditingController _feeController;
  late final TextEditingController _notesController;
  List<String> _knownLocations = const [];
  bool _saving = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _amountController = TextEditingController(
        text: existing == null
            ? ''
            : CurrencyFormatter.toInputText(existing.deliveryAmount));
    _feeController = TextEditingController(
        text: existing == null
            ? ''
            : CurrencyFormatter.toInputText(existing.deliveryFee));
    _notesController = TextEditingController(text: existing?.notes ?? '');
    _amountController.addListener(_onChanged);
    _feeController.addListener(_onChanged);
    _loadLocations();
  }

  Future<void> _loadLocations() async {
    try {
      final locations =
          await AppScope.of(context).repository.distinctLocations();
      if (mounted) setState(() => _knownLocations = locations);
    } catch (_) {
      // Autocomplete is a convenience; ignore failures.
    }
  }

  void _onChanged() => setState(() {});

  @override
  void dispose() {
    _amountController.dispose();
    _feeController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    final location = _locationController?.text.trim() ?? '';
    // Amount and fee are optional; blank means ₱0.
    final amount = CurrencyFormatter.parse(_amountController.text) ?? 0;
    final fee = CurrencyFormatter.parse(_feeController.text) ?? 0;
    final notes = Delivery.cleanNotes(_notesController.text);

    setState(() => _saving = true);
    final repository = AppScope.of(context).repository;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final existing = widget.existing;
      if (existing == null) {
        // The delivery date is captured here, once, and never changes.
        await repository.add(Delivery.create(
          location: location,
          deliveryAmount: amount,
          deliveryFee: fee,
          notes: notes,
        ));
      } else {
        await repository.update(existing.copyWith(
          location: location,
          deliveryAmount: amount,
          deliveryFee: fee,
          notes: notes,
          clearNotes: notes == null,
        ));
      }
      messenger.showSnackBar(SnackBar(
        content: Text('${_isEditing ? 'Updated' : 'Saved'} $location - '
            '${CurrencyFormatter.format(amount + fee)}'),
      ));
      navigator.pop();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not save: $e')));
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    final navigator = Navigator.of(context);
    final deleted = await confirmAndDeleteDelivery(context, existing);
    if (deleted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final amount = CurrencyFormatter.parse(_amountController.text) ?? 0;
    final fee = CurrencyFormatter.parse(_feeController.text) ?? 0;
    final existing = widget.existing;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit delivery' : 'Add delivery'),
        actions: [
          if (_isEditing)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: _saving ? null : _delete,
            ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Autocomplete<String>(
                initialValue: TextEditingValue(text: existing?.location ?? ''),
                optionsBuilder: (value) {
                  final query = value.text.trim().toLowerCase();
                  if (query.isEmpty) return const Iterable<String>.empty();
                  return _knownLocations.where((l) {
                    final lower = l.toLowerCase();
                    return lower.contains(query) && lower != query;
                  });
                },
                fieldViewBuilder:
                    (context, controller, focusNode, onFieldSubmitted) {
                  _locationController = controller;
                  return TextFormField(
                    controller: controller,
                    focusNode: focusNode,
                    autofocus: !_isEditing,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Delivery location',
                      hintText: 'e.g. Olongapo',
                      prefixIcon: Icon(Icons.place_outlined),
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Enter the delivery location'
                        : null,
                  );
                },
              ),
              const SizedBox(height: 16),
              _MoneyField(
                controller: _amountController,
                label: 'Delivery amount (optional)',
                icon: Icons.payments_outlined,
              ),
              const SizedBox(height: 16),
              _MoneyField(
                controller: _feeController,
                label: 'Delivery fee (optional)',
                hint: 'Leave blank if none',
                icon: Icons.receipt_long_outlined,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _notesController,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  prefixIcon: Icon(Icons.notes_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                color: theme.colorScheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _TotalLine('Delivery amount', amount),
                      _TotalLine('Delivery fee', fee),
                      const Divider(),
                      _TotalLine('Total', amount + fee, strong: true),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.event_outlined,
                      size: 18, color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      existing == null
                          ? 'The date and time are recorded automatically '
                              'when you save.'
                          : 'Recorded ${DateFormatter.dateTime(existing.date)}. '
                              'Editing does not change this date.',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.check),
                label: Text(_isEditing ? 'Save changes' : 'Save delivery'),
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52)),
              ),
              if (_isEditing) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _saving ? null : _delete,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete delivery'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    foregroundColor: theme.colorScheme.error,
                    side: BorderSide(color: theme.colorScheme.error),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MoneyField extends StatelessWidget {
  const _MoneyField({
    required this.controller,
    required this.label,
    required this.icon,
    this.hint,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.next,
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon),
        prefixText: '${CurrencyFormatter.symbol} ',
        border: const OutlineInputBorder(),
      ),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (text.isEmpty) return null; // Optional: blank counts as ₱0.
        if (CurrencyFormatter.parse(text) == null) {
          return 'Enter a valid amount, e.g. 500 or 49.50';
        }
        return null;
      },
    );
  }
}

class _TotalLine extends StatelessWidget {
  const _TotalLine(this.label, this.centavos, {this.strong = false});

  final String label;
  final int centavos;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style =
        (strong ? theme.textTheme.titleLarge : theme.textTheme.bodyLarge)
            ?.copyWith(
      color: theme.colorScheme.onSecondaryContainer,
      fontWeight: strong ? FontWeight.bold : null,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(CurrencyFormatter.format(centavos), style: style),
        ],
      ),
    );
  }
}
