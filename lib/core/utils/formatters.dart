import 'package:intl/intl.dart';

final _won = NumberFormat('#,###');

/// 5000 -> "₩5,000"
String formatWon(int amount) => '₩${_won.format(amount)}';

/// Today's date in Korea (KST, UTC+9), whatever the phone's timezone.
/// All borrowing dates are Korean calendar dates, matching the database.
DateTime kstToday([DateTime? now]) {
  final k = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 9));
  return DateTime(k.year, k.month, k.day);
}

/// Strips the time from a date.
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// "2026-10-15" for the database.
String toDbDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

DateTime parseDbDate(String s) => DateTime.parse(s);

/// "Oct 15"
String formatShortDate(DateTime d) => DateFormat('MMM d').format(d);

/// "Oct 15 – Oct 18" (or a single day).
String formatDateRange(DateTime start, DateTime end) => start == end
    ? formatShortDate(start)
    : '${formatShortDate(start)} – ${formatShortDate(end)}';

/// Inclusive number of days: Oct 15 – Oct 17 = 3 days.
int daysInclusive(DateTime start, DateTime end) =>
    dateOnly(end).difference(dateOnly(start)).inDays + 1;

/// "just now", "5 min ago", "3 h ago", "2 days ago", "Oct 2"
String timeAgo(DateTime time, [DateTime? now]) {
  final diff = (now ?? DateTime.now()).difference(time);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  if (diff.inDays < 7) {
    return diff.inDays == 1 ? '1 day ago' : '${diff.inDays} days ago';
  }
  return formatShortDate(time);
}
