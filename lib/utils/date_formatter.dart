import 'package:intl/intl.dart';

class DateFormatter {
  DateFormatter._();

  static final _longDay = DateFormat('EEE, MMM d, yyyy');
  static final _shortDay = DateFormat('MMM d, yyyy');
  static final _time = DateFormat('h:mm a');
  static final _time24 = DateFormat('HH:mm');
  static final _dateTime = DateFormat('MMM d, yyyy h:mm a');
  static final _month = DateFormat('MMMM yyyy');
  static final _dayKey = DateFormat('yyyy-MM-dd');
  static final _monthKey = DateFormat('yyyy-MM');
  static final _fileStamp = DateFormat('yyyy-MM-dd_HHmmss');

  /// `Fri, Nov 6, 2026`
  static String longDay(DateTime d) => _longDay.format(d);

  /// `Nov 6, 2026`
  static String shortDay(DateTime d) => _shortDay.format(d);

  /// `12:07 PM`
  static String time(DateTime d) => _time.format(d);

  /// `12:07`
  static String time24(DateTime d) => _time24.format(d);

  /// `Nov 6, 2026 12:07 PM`
  static String dateTime(DateTime d) => _dateTime.format(d);

  /// `November 2026`
  static String month(DateTime d) => _month.format(d);

  /// `2026-11-06`
  static String dayKey(DateTime d) => _dayKey.format(d);

  /// `2026-11`
  static String monthKey(DateTime d) => _monthKey.format(d);

  /// `2026-11-06_120729`
  static String fileStamp(DateTime d) => _fileStamp.format(d);

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
