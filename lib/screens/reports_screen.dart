import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../app_scope.dart';
import '../database/delivery_repository.dart';
import '../models/delivery.dart';
import '../models/report_period.dart';
import '../services/export_service.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_formatter.dart';
import '../widgets/motion.dart';
import '../widgets/summary_card.dart';

enum _PeriodKind { today, thisMonth, month, range, all }

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportData {
  const _ReportData(this.totals, this.days);

  final DeliveryTotals totals;
  final List<DailyTotals> days;
}

class _ReportsScreenState extends State<ReportsScreen> {
  late final DeliveryRepository _repository;
  late final ExportService _export;
  late Future<_ReportData> _future;
  _PeriodKind _kind = _PeriodKind.thisMonth;
  ReportPeriod _period = _thisMonth();
  ExportFormat? _exporting;

  static ReportPeriod _thisMonth() {
    final now = DateTime.now();
    return ReportPeriod.month(now.year, now.month);
  }

  @override
  void initState() {
    super.initState();
    final scope = AppScope.of(context);
    _repository = scope.repository;
    _export = scope.export;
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

  Future<_ReportData> _load() async {
    final totals = await _repository.totalsInRange(_period.start, _period.end);
    final days = await _repository.dailyTotals(_period.start, _period.end);
    return _ReportData(totals, days);
  }

  void _setPeriod(_PeriodKind kind, ReportPeriod period) {
    _kind = kind;
    _period = period;
    _reload();
  }

  Future<void> _selectKind(_PeriodKind kind) async {
    switch (kind) {
      case _PeriodKind.today:
        _setPeriod(kind, ReportPeriod.day(DateTime.now()));
      case _PeriodKind.thisMonth:
        _setPeriod(kind, _thisMonth());
      case _PeriodKind.all:
        _setPeriod(kind, ReportPeriod.allTime);
      case _PeriodKind.month:
        await _pickMonth();
      case _PeriodKind.range:
        await _pickRange();
    }
  }

  Future<void> _pickMonth() async {
    final messenger = ScaffoldMessenger.of(context);
    final months = await _repository.availableMonths();
    if (!mounted) return;
    if (months.isEmpty) {
      messenger.showSnackBar(
          const SnackBar(content: Text('No deliveries recorded yet.')));
      return;
    }
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Choose month'),
        children: [
          for (final m in months)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(m),
              child: Text(DateFormatter.month(m)),
            ),
        ],
      ),
    );
    if (picked != null) {
      _setPeriod(
          _PeriodKind.month, ReportPeriod.month(picked.year, picked.month));
    }
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: DateTimeRange(
          start: DateTime(now.year, now.month),
          end: DateFormatter.dateOnly(now)),
    );
    if (range != null) {
      _setPeriod(_PeriodKind.range, ReportPeriod.range(range.start, range.end));
    }
  }

  Future<void> _runExport(ExportFormat format) async {
    if (_exporting != null) return;
    setState(() => _exporting = format);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final deliveries = await _repository
          .getInRange(_period.start, _period.end, newestFirst: false);
      final file = await _export.export(format, deliveries, _period);
      messenger.showSnackBar(
          SnackBar(content: Text('Saved ${p.basename(file.path)}')));
      await _export.shareFile(file,
          subject: 'DeliveryTrack report - ${_period.label}');
    } catch (e) {
      messenger.showSnackBar(
          SnackBar(content: Text('${format.label} export failed: $e')));
    } finally {
      if (mounted) setState(() => _exporting = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: FutureBuilder<_ReportData>(
        future: _future,
        builder: (context, snapshot) {
          final data = snapshot.data;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  _chip('Today', _PeriodKind.today),
                  _chip('This month', _PeriodKind.thisMonth),
                  _chip('Choose month', _PeriodKind.month),
                  _chip('Date range', _PeriodKind.range),
                  _chip('All time', _PeriodKind.all),
                ],
              ),
              const SizedBox(height: 12),
              FadeSwitcher(
                child: snapshot.hasError && data == null
                    ? Text('Error: ${snapshot.error}',
                        key: const ValueKey('error'))
                    : data == null
                        ? const Padding(
                            key: ValueKey('loading'),
                            padding: EdgeInsets.all(32),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        : Column(
                            key: const ValueKey('content'),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: _results(context, data),
                          ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _results(BuildContext context, _ReportData data) {
    final theme = Theme.of(context);
    return [
      SummaryCard(
        title: _period.label,
        totals: data.totals,
        emphasized: true,
      ),
      const SizedBox(height: 16),
      Text('Export', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      Row(
        children: [
          for (final format in ExportFormat.values) ...[
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _exporting == null ? () => _runExport(format) : null,
                icon: _exporting == format
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(_iconFor(format)),
                label: Text(format.label),
              ),
            ),
            if (format != ExportFormat.values.last) const SizedBox(width: 8),
          ],
        ],
      ),
      const SizedBox(height: 24),
      Text('Daily breakdown', style: theme.textTheme.titleMedium),
      const SizedBox(height: 4),
      if (data.days.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Text('No deliveries in this period.',
              textAlign: TextAlign.center),
        )
      else
        for (final day in data.days)
          Card(
            margin: const EdgeInsets.symmetric(vertical: 4),
            child: ListTile(
              title: Text(DateFormatter.longDay(day.day)),
              subtitle: Text(
                '${day.totals.count} '
                '${day.totals.count == 1 ? 'delivery' : 'deliveries'}'
                ' · Amount ${CurrencyFormatter.format(day.totals.amount)}'
                ' · Fees ${CurrencyFormatter.format(day.totals.fee)}',
              ),
              trailing: Text(
                CurrencyFormatter.format(day.totals.total),
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ),
    ];
  }

  Widget _chip(String label, _PeriodKind kind) => ChoiceChip(
        label: Text(label),
        selected: _kind == kind,
        onSelected: (_) => _selectKind(kind),
      );

  static IconData _iconFor(ExportFormat format) => switch (format) {
        ExportFormat.excel => Icons.table_chart_outlined,
        ExportFormat.pdf => Icons.picture_as_pdf_outlined,
        ExportFormat.csv => Icons.description_outlined,
      };
}
