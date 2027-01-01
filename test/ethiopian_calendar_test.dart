import 'package:flutter_test/flutter_test.dart';
import 'package:wuludebrihan/data/ethiopian_calendar.dart';

void main() {
  test('known Gregorian -> Ethiopian conversions', () {
    expect(EthiopianDate.fromGregorian(DateTime(2024, 9, 11)), const EthiopianDate(2017, 1, 1));
    expect(EthiopianDate.fromGregorian(DateTime(2023, 9, 12)), const EthiopianDate(2016, 1, 1));
    expect(EthiopianDate.fromGregorian(DateTime(2025, 1, 7)), const EthiopianDate(2017, 4, 29)); // Genna
    expect(EthiopianDate.fromGregorian(DateTime(2025, 1, 19)), const EthiopianDate(2017, 5, 11)); // Timkat
    expect(EthiopianDate.fromGregorian(DateTime(2024, 9, 27)), const EthiopianDate(2017, 1, 17)); // Meskel
    expect(EthiopianDate.fromGregorian(DateTime(2023, 9, 11)), const EthiopianDate(2015, 13, 6)); // leap Pagume
  });

  test('round trips every day for several years', () {
    var day = DateTime(2020, 1, 1);
    for (var i = 0; i < 365 * 8; i++) {
      final eth = EthiopianDate.fromGregorian(day);
      expect(eth.toGregorian(), day, reason: '$day -> $eth');
      expect(eth.day, inInclusiveRange(1, EthiopianDate.daysInMonth(eth.year, eth.month)));
      day = DateTime(day.year, day.month, day.day + 1);
    }
  });

  test('formats in Amharic', () {
    expect(const EthiopianDate(2017, 1, 17).format(), 'መስከረም 17 ቀን 2017 ዓ.ም.');
    expect(EthiopianDate.isLeapYear(2015), isTrue);
    expect(EthiopianDate.daysInMonth(2015, 13), 6);
    expect(EthiopianDate.daysInMonth(2016, 13), 5);
  });
}
