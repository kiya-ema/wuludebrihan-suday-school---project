/// Ethiopian (Ge'ez) calendar conversion via Julian Day Numbers.
class EthiopianDate {
  const EthiopianDate(this.year, this.month, this.day);

  final int year;

  /// 1 = መስከረም … 13 = ጳጉሜን.
  final int month;
  final int day;

  static const _jdnOffset = 1723856;

  static const monthNames = [
    'መስከረም', 'ጥቅምት', 'ኅዳር', 'ታኅሣሥ', 'ጥር', 'የካቲት', 'መጋቢት',
    'ሚያዝያ', 'ግንቦት', 'ሰኔ', 'ሐምሌ', 'ነሐሴ', 'ጳጉሜን',
  ];

  static const weekdayNames = ['ሰኞ', 'ማክሰኞ', 'ረቡዕ', 'ሐሙስ', 'ዓርብ', 'ቅዳሜ', 'እሑድ'];

  static bool isLeapYear(int year) => year % 4 == 3;

  static int daysInMonth(int year, int month) =>
      month < 13 ? 30 : (isLeapYear(year) ? 6 : 5);

  factory EthiopianDate.fromGregorian(DateTime date) =>
      EthiopianDate.fromJdn(_gregorianToJdn(date.year, date.month, date.day));

  factory EthiopianDate.fromJdn(int jdn) {
    final r = (jdn - _jdnOffset) % 1461;
    final n = r % 365 + 365 * (r ~/ 1460);
    final year = 4 * ((jdn - _jdnOffset) ~/ 1461) + r ~/ 365 - r ~/ 1460;
    return EthiopianDate(year, n ~/ 30 + 1, n % 30 + 1);
  }

  int toJdn() => _jdnOffset + 365 + 365 * (year - 1) + year ~/ 4 + 30 * month + day - 31;

  DateTime toGregorian() {
    final jdn = toJdn();
    // Inverse of _gregorianToJdn (Fliegel–Van Flandern).
    var l = jdn + 68569;
    final n = (4 * l) ~/ 146097;
    l = l - (146097 * n + 3) ~/ 4;
    final i = (4000 * (l + 1)) ~/ 1461001;
    l = l - (1461 * i) ~/ 4 + 31;
    final j = (80 * l) ~/ 2447;
    final d = l - (2447 * j) ~/ 80;
    l = j ~/ 11;
    final m = j + 2 - 12 * l;
    final y = 100 * (n - 49) + i + l;
    return DateTime(y, m, d);
  }

  static int _gregorianToJdn(int year, int month, int day) {
    final a = (14 - month) ~/ 12;
    final y = year + 4800 - a;
    final m = month + 12 * a - 3;
    return day + (153 * m + 2) ~/ 5 + 365 * y + y ~/ 4 - y ~/ 100 + y ~/ 400 - 32045;
  }

  String get monthName => monthNames[month - 1];

  String format() => '$monthName $day ቀን $year ዓ.ም.';

  @override
  bool operator ==(Object other) =>
      other is EthiopianDate && other.year == year && other.month == month && other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => 'EthiopianDate($year-$month-$day)';
}
