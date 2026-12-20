import 'package:flutter_test/flutter_test.dart';

import '../lib/utils/mededeling_date.dart';

void main() {
  group('Mededeling date helpers', () {
    final DateTime date = DateTime(2026, 12, 20);

    test('formats the date as day/month/year', () {
      expect(formatMededelingDate(date), '20/12/2026');
    });

    test('appends the date to a free-text communication', () {
      expect(
        appendDateToMededeling('Zomerfeest', date),
        'Zomerfeest - 20/12/2026',
      );
    });

    test('does not append the same date twice', () {
      expect(
        appendDateToMededeling('Zomerfeest - 20/12/2026', date),
        'Zomerfeest - 20/12/2026',
      );
    });

    test('identifies Belgian structured communications', () {
      expect(
        isBelgianStructuredCommunication('+++123/4567/89012+++'),
        isTrue,
      );
      expect(isBelgianStructuredCommunication('Zomerfeest'), isFalse);
    });
  });
}
