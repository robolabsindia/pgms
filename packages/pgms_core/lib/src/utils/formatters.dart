import 'package:intl/intl.dart';

/// Indian-format currency, e.g. `₹1,25,000`.
String inr(num value, {bool compact = false, bool withSymbol = true}) {
  final formatter = compact
      ? NumberFormat.compactCurrency(locale: 'en_IN', symbol: '₹', decimalDigits: 1)
      : NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
  final text = formatter.format(value);
  return withSymbol ? text : text.replaceAll('₹', '').trim();
}

/// `12 Mar 2026`
String shortDate(DateTime value) => DateFormat('d MMM yyyy').format(value);

/// `12 Mar`
String dayMonth(DateTime value) => DateFormat('d MMM').format(value);

/// `Mar 2026`
String monthLabel(DateTime value) => DateFormat('MMM yyyy').format(value);

/// `2026-03`
String periodKey(DateTime value) => DateFormat('yyyy-MM').format(value);

/// `2026-03-12`
String isoDate(DateTime value) => DateFormat('yyyy-MM-dd').format(value);

/// `just now`, `5m ago`, `3h ago`, `2d ago`, else short date.
String relativeTime(DateTime value) {
  final diff = DateTime.now().difference(value);
  if (diff.inSeconds < 60) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return shortDate(value);
}

/// `March 2026` — used for invoice period headings.
String longMonth(String period) {
  final parts = period.split('-');
  if (parts.length != 2) return period;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  if (year == null || month == null || month < 1 || month > 12) return period;
  return DateFormat('MMMM yyyy').format(DateTime(year, month));
}

String titleCase(String value) {
  if (value.isEmpty) return value;
  return value
      .split(RegExp(r'[_\s]+'))
      .where((part) => part.isNotEmpty)
      .map((part) => part[0].toUpperCase() + part.substring(1))
      .join(' ');
}
