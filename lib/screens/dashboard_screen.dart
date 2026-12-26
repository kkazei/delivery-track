import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../database/delivery_repository.dart';
import '../models/delivery.dart';
import '../utils/date_formatter.dart';
import '../widgets/animated_item_list.dart';
import '../widgets/delivery_card.dart';
import '../widgets/motion.dart';
import '../widgets/animated_currency.dart';
import 'add_delivery_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardData {
  const _DashboardData({
    required this.today,
    required this.todayDeliveries,
    required this.loadedAt,
  });

  final DeliveryTotals today;
  final List<Delivery> todayDeliveries;
  final DateTime loadedAt;
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final DeliveryRepository _repository;
  late final AppLifecycleListener _lifecycle;
  late Future<_DashboardData> _future;

  @override
  void initState() {
    super.initState();
    _repository = AppScope.of(context).repository;
    _repository.revision.addListener(_reload);
    // Re-check "today" when returning to the app (the date may have changed).
    _lifecycle = AppLifecycleListener(onResume: _reload);
    _future = _load();
  }

  @override
  void dispose() {
    _repository.revision.removeListener(_reload);
    _lifecycle.dispose();
    super.dispose();
  }

  void _reload() {
    if (!mounted) return;
    setState(() => _future = _load());
  }

  Future<_DashboardData> _load() async {
    final now = DateTime.now();
    return _DashboardData(
      today: await _repository.totalsForDay(now),
      todayDeliveries: await _repository.getByDay(now, limit: 10),
      loadedAt: now,
    );
  }

  List<AnimatedItem> _items(BuildContext context, _DashboardData data) => [
        AnimatedItem(
          'today',
          _TodayCard(day: data.loadedAt, totals: data.today),
        ),
        AnimatedItem(
          'today-deliveries-title',
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 4),
            child: Text("Today's deliveries",
                style: Theme.of(context).textTheme.titleMedium),
          ),
        ),
        if (data.todayDeliveries.isEmpty)
          const AnimatedItem(
            'empty',
            Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Text(
                'No deliveries today.\nTap "Add delivery" to record one.',
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          for (final d in data.todayDeliveries)
            AnimatedItem(
              'delivery-${d.id}',
              DeliveryCard(
                delivery: d,
                onEdit: () => openDeliveryEditor(context, existing: d),
                onDelete: () => confirmAndDeleteDelivery(context, d),
              ),
            ),
      ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('DeliveryTrack')),
      body: FutureBuilder<_DashboardData>(
        future: _future,
        builder: (context, snapshot) {
          final data = snapshot.data;
          final Widget child;
          if (snapshot.hasError && data == null) {
            child = Center(
              key: const ValueKey('error'),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Could not load deliveries:\n${snapshot.error}',
                    textAlign: TextAlign.center),
              ),
            );
          } else if (data == null) {
            child = const Center(
              key: ValueKey('loading'),
              child: CircularProgressIndicator(),
            );
          } else {
            child = RefreshIndicator(
              key: const ValueKey('content'),
              onRefresh: () async {
                _reload();
                await _future;
              },
              child: AnimatedItemList(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                items: _items(context, data),
              ),
            );
          }
          return FadeSwitcher(child: child);
        },
      ),
    );
  }
}

/// Today's delivery amount and delivery fees, shown as two separate pills.
class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.day, required this.totals});

  final DateTime day;
  final DeliveryTotals totals;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final count = totals.count;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Today',
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w600)),
              ),
              Text('$count ${count == 1 ? 'delivery' : 'deliveries'}',
                  style: theme.textTheme.labelLarge
                      ?.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
          Text(DateFormatter.longDay(day),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _Pill(
                  label: 'Delivery amount',
                  icon: Icons.payments_outlined,
                  centavos: totals.amount,
                  background: scheme.primaryContainer,
                  foreground: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Pill(
                  label: 'Delivery fees',
                  icon: Icons.receipt_long_outlined,
                  centavos: totals.fee,
                  background: scheme.tertiaryContainer,
                  foreground: scheme.onTertiaryContainer,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.icon,
    required this.centavos,
    required this.background,
    required this.foreground,
  });

  final String label;
  final IconData icon;
  final int centavos;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: foreground),
              const SizedBox(width: 6),
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelLarge?.copyWith(color: foreground)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedCurrency(centavos,
                style: text.headlineSmall
                    ?.copyWith(color: foreground, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
