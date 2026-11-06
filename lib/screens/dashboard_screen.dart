import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../database/delivery_repository.dart';
import '../models/delivery.dart';
import '../utils/date_formatter.dart';
import '../widgets/animated_item_list.dart';
import '../widgets/delivery_card.dart';
import '../widgets/motion.dart';
import '../widgets/summary_card.dart';
import 'add_delivery_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardData {
  const _DashboardData({
    required this.today,
    required this.month,
    required this.allTime,
    required this.recent,
    required this.loadedAt,
  });

  final DeliveryTotals today;
  final DeliveryTotals month;
  final DeliveryTotals allTime;
  final List<Delivery> recent;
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
      month: await _repository.totalsForMonth(now.year, now.month),
      allTime: await _repository.totalsAll(),
      recent: await _repository.recent(limit: 10),
      loadedAt: now,
    );
  }

  List<AnimatedItem> _items(BuildContext context, _DashboardData data) => [
        AnimatedItem(
          'today',
          SummaryCard(
            title: 'Today',
            subtitle: DateFormatter.longDay(data.loadedAt),
            totals: data.today,
            emphasized: true,
          ),
        ),
        AnimatedItem(
          'month',
          SummaryCard(
            title: 'This month',
            subtitle: DateFormatter.month(data.loadedAt),
            totals: data.month,
          ),
        ),
        AnimatedItem(
            'all', SummaryCard(title: 'All time', totals: data.allTime)),
        AnimatedItem(
          'recent-title',
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 4),
            child: Text('Recent deliveries',
                style: Theme.of(context).textTheme.titleMedium),
          ),
        ),
        if (data.recent.isEmpty)
          const AnimatedItem(
            'empty',
            Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Text(
                'No deliveries yet.\nTap "Add delivery" to record your first one.',
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          for (final d in data.recent)
            AnimatedItem(
              'delivery-${d.id}',
              DeliveryCard(
                delivery: d,
                onTap: () => openDeliveryEditor(context, existing: d),
                onLongPress: () => confirmAndDeleteDelivery(context, d),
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
