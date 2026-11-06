import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../database/delivery_repository.dart';
import '../models/delivery.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_formatter.dart';
import '../widgets/animated_item_list.dart';
import '../widgets/delivery_card.dart';
import '../widgets/motion.dart';
import '../widgets/summary_card.dart';
import 'add_delivery_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  /// Sentinel meaning "all months".
  static final _allMonths = DateTime(1);

  late final DeliveryRepository _repository;
  late Future<List<Delivery>> _future;
  List<DateTime> _months = const [];
  DateTime _month = _allMonths;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _repository = AppScope.of(context).repository;
    _repository.revision.addListener(_reload);
    _future = _load();
  }

  @override
  void dispose() {
    _repository.revision.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    if (!mounted) return;
    setState(() => _future = _load());
  }

  Future<List<Delivery>> _load() async {
    final months = await _repository.availableMonths();
    final deliveries = _month == _allMonths
        ? await _repository.getAll()
        : await _repository.getByMonth(_month.year, _month.month);
    if (mounted) setState(() => _months = months);
    return deliveries;
  }

  List<Delivery> _filter(List<Delivery> all) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all
        .where((d) =>
            d.location.toLowerCase().contains(q) ||
            (d.notes?.toLowerCase().contains(q) ?? false))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final monthItems = <DateTime>{
      _allMonths,
      ..._months,
      _month,
    }.toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Delivery history')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search location or notes',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                const SizedBox(width: 12),
                DropdownButton<DateTime>(
                  value: _month,
                  onChanged: (value) {
                    if (value == null) return;
                    _month = value;
                    _reload();
                  },
                  items: [
                    for (final m in monthItems)
                      DropdownMenuItem(
                        value: m,
                        child: Text(m == _allMonths
                            ? 'All months'
                            : DateFormatter.month(m)),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Delivery>>(
              future: _future,
              builder: (context, snapshot) {
                final all = snapshot.data;
                final Widget child;
                if (snapshot.hasError && all == null) {
                  child = Center(
                      key: const ValueKey('error'),
                      child: Text('Error: ${snapshot.error}'));
                } else if (all == null) {
                  child = const Center(
                      key: ValueKey('loading'),
                      child: CircularProgressIndicator());
                } else {
                  child = KeyedSubtree(
                    key: const ValueKey('content'),
                    child: _buildList(context, _filter(all)),
                  );
                }
                return FadeSwitcher(child: child);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(BuildContext context, List<Delivery> deliveries) {
    final theme = Theme.of(context);
    final label =
        _month == _allMonths ? 'All time' : DateFormatter.month(_month);

    // Group by calendar day (input is newest first).
    final groups = <DateTime, List<Delivery>>{};
    for (final d in deliveries) {
      groups.putIfAbsent(DateFormatter.dateOnly(d.date), () => []).add(d);
    }

    final items = <AnimatedItem>[
      AnimatedItem(
        'summary',
        SummaryCard(
          title: label,
          subtitle: _query.isEmpty ? null : 'Matching "$_query"',
          totals: DeliveryTotals.fromList(deliveries),
        ),
      ),
      if (deliveries.isEmpty)
        const AnimatedItem(
          'empty',
          Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Text('No deliveries found.', textAlign: TextAlign.center),
          ),
        ),
    ];

    for (final entry in groups.entries) {
      final dayTotals = DeliveryTotals.fromList(entry.value);
      items.add(AnimatedItem(
        'day-${DateFormatter.dayKey(entry.key)}',
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(DateFormatter.longDay(entry.key),
                    style: theme.textTheme.titleSmall),
              ),
              Text(
                '${CurrencyFormatter.format(dayTotals.total)} '
                '(fees ${CurrencyFormatter.format(dayTotals.fee)})',
                style: theme.textTheme.labelLarge
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
            ],
          ),
        ),
      ));
      for (final d in entry.value) {
        items.add(AnimatedItem(
          'delivery-${d.id}',
          DeliveryCard(
            delivery: d,
            showDate: false,
            onTap: () => openDeliveryEditor(context, existing: d),
            onLongPress: () => confirmAndDeleteDelivery(context, d),
          ),
        ));
      }
    }

    return RefreshIndicator(
      onRefresh: () async {
        _reload();
        await _future;
      },
      child: AnimatedItemList(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        items: items,
      ),
    );
  }
}
