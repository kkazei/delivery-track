import '../utils/date_formatter.dart';

/// A reporting window. [start] is inclusive, [end] is exclusive; both null
/// means "all time".
class ReportPeriod {
  const ReportPeriod({
    required this.label,
    required this.slug,
    this.start,
    this.end,
  });

  factory ReportPeriod.day(DateTime day) {
    final start = DateFormatter.dateOnly(day);
    return ReportPeriod(
      label: DateFormatter.longDay(start),
      slug: DateFormatter.dayKey(start),
      start: start,
      end: DateTime(start.year, start.month, start.day + 1),
    );
  }

  factory ReportPeriod.month(int year, int month) {
    final start = DateTime(year, month);
    return ReportPeriod(
      label: DateFormatter.month(start),
      slug: DateFormatter.monthKey(start),
      start: start,
      end: DateTime(year, month + 1),
    );
  }

  /// Inclusive range of calendar days.
  factory ReportPeriod.range(DateTime from, DateTime to) {
    final start = DateFormatter.dateOnly(from);
    final last = DateFormatter.dateOnly(to);
    return ReportPeriod(
      label:
          '${DateFormatter.shortDay(start)} to ${DateFormatter.shortDay(last)}',
      slug: '${DateFormatter.dayKey(start)}_to_${DateFormatter.dayKey(last)}',
      start: start,
      end: DateTime(last.year, last.month, last.day + 1),
    );
  }

  static const allTime = ReportPeriod(label: 'All time', slug: 'All-time');

  final String label;

  /// File-name-safe identifier, e.g. `2026-11`.
  final String slug;
  final DateTime? start;
  final DateTime? end;
}
