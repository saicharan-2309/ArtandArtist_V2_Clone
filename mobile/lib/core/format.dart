/// Date and number formatting in the prototype's style
/// ("Sat, 24 Oct", "6:30 pm", "★ 3.9"). Kept dependency-free on purpose.
abstract final class Fmt {
  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// "Sat, 24 Oct"
  static String dayDate(DateTime d) =>
      '${_days[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';

  /// "24 Oct"
  static String date(DateTime d) => '${d.day} ${_months[d.month - 1]}';

  /// "OCT"
  static String monthShort(DateTime d) => _months[d.month - 1].toUpperCase();

  /// "6:30 pm", "7:00 am"
  static String time(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'am' : 'pm'}';
  }

  /// "Mon, 19 Oct · 6:30 pm"
  static String dayDateTime(DateTime d) => '${dayDate(d)} · ${time(d)}';

  /// 3.93 → "3.9", 4.0 → "4"
  static String rating(double v) {
    final r = (v * 10).round() / 10;
    return r == r.roundToDouble() ? r.toInt().toString() : r.toStringAsFixed(1);
  }
}
