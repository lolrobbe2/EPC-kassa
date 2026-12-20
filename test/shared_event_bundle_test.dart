import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:epc_qr_code/models/begunstigde.dart';
import 'package:epc_qr_code/models/event.dart';
import 'package:epc_qr_code/models/price_card.dart';
import 'package:epc_qr_code/utils/shared_event_bundle.dart';

void main() {
  group('SharedEventBundle', () {
    final Begunstigde beneficiary = Begunstigde(
      id: 'beneficiary-1',
      naam: 'Voorbeeldbegunstigde',
      iban: 'BE71096123456769',
      bic: 'GEBABEBB',
    );
    final Event event = Event(
      id: 'event-1',
      begunstigdeIban: beneficiary.iban!,
      naam: 'Zomerfeest',
      mededeling: 'Zomerfeest 20/12/2026',
      createdAt: DateTime.utc(2026, 12, 20),
    );
    final List<PriceCard> cards = <PriceCard>[
      PriceCard(
        id: 'card-1',
        eventId: event.id,
        naam: 'Standaardticket',
        unitPriceCents: 1250,
        description: 'Toegang voor volwassenen',
      ),
      PriceCard(
        id: 'card-2',
        eventId: event.id,
        naam: 'Kinderticket',
        unitPriceCents: 750,
      ),
    ];

    test('encodes and decodes beneficiary, event and price cards', () {
      final SharedEventBundle original = SharedEventBundle(
        begunstigde: beneficiary,
        event: event,
        priceCards: cards,
      );

      final SharedEventBundle decoded =
          SharedEventBundle.fromToken(original.encodeToken());

      expect(decoded.begunstigde.iban, beneficiary.iban);
      expect(decoded.begunstigde.bic, beneficiary.bic);
      expect(decoded.event.naam, event.naam);
      expect(decoded.event.mededeling, event.mededeling);
      expect(decoded.priceCards, hasLength(2));
      expect(decoded.priceCards.first.naam, 'Standaardticket');
      expect(decoded.priceCards.first.unitPriceCents, 1250);
    });

    test('builds a GitHub Pages QR URL with the import data in its fragment', () {
      final String url = SharedEventBundle.buildShareUrl(
        baseUri: Uri.parse('https://example.github.io/EPC-QR-CODE/'),
        begunstigde: beneficiary,
        event: event,
        priceCards: cards,
      );
      final Uri shareUri = Uri.parse(url);

      expect(shareUri.scheme, 'https');
      expect(shareUri.path, '/EPC-QR-CODE/');
      expect(shareUri.query, isEmpty);
      expect(shareUri.fragment.startsWith('/?share='), isTrue);
      expect(url.length, lessThan(SharedEventBundle.maxQrUrlBytes));

      final String encodedToken = Uri.splitQueryString(
        shareUri.fragment.substring(2),
      )['share']!;
      expect(
        SharedEventBundle.fromToken(encodedToken).event.id,
        event.id,
      );
    });

    test('rejects local development URLs because another phone cannot open them', () {
      expect(
        () => SharedEventBundle.buildShareUrl(
          baseUri: Uri.parse('http://localhost:5000/'),
          begunstigde: beneficiary,
          event: event,
          priceCards: cards,
        ),
        throwsFormatException,
      );
    });

    test('does not put transaction history in the shared representation', () {
      final SharedEventBundle bundle = SharedEventBundle(
        begunstigde: beneficiary,
        event: event,
        priceCards: cards,
      );
      final String token = bundle.encodeToken();
      final bool compressed = token.startsWith('z1.');
      final String encoded = compressed ? token.substring(3) : token;
      final List<int> encodedBytes =
          base64Url.decode(base64Url.normalize(encoded));
      final List<int> payloadBytes = compressed
          ? ZLibDecoder().decodeBytes(encodedBytes, verify: true)
          : encodedBytes;
      final String jsonText = utf8.decode(payloadBytes);

      expect(jsonText.toLowerCase(), isNot(contains('transaction')));
      expect(jsonText.toLowerCase(), isNot(contains('transactions')));
    });

    test('uses compression when it reduces size and keeps legacy tokens readable', () {
      final List<PriceCard> manyCards = List<PriceCard>.generate(
        6,
        (int index) => PriceCard(
          id: 'bulk-card-$index',
          eventId: event.id,
          naam: 'Herbruikbare prijskaart $index',
          unitPriceCents: 250,
          description:
              'Een omschrijving die vaak terugkomt zodat ZLIB de gedeelde gegevens kleiner kan maken.',
        ),
      );
      final SharedEventBundle bundle = SharedEventBundle(
        begunstigde: beneficiary,
        event: event,
        priceCards: manyCards,
      );
      final String compressedToken = bundle.encodeToken();
      expect(compressedToken.startsWith('z1.'), isTrue);
      expect(
        SharedEventBundle.fromToken(compressedToken).priceCards,
        hasLength(6),
      );

      final List<int> compressedBytes = base64Url.decode(
        base64Url.normalize(compressedToken.substring(3)),
      );
      final List<int> originalJsonBytes =
          ZLibDecoder().decodeBytes(compressedBytes, verify: true);
      final String legacyToken =
          base64Url.encode(originalJsonBytes).replaceAll('=', '');
      expect(
        SharedEventBundle.fromToken(legacyToken).priceCards,
        hasLength(6),
      );
    });

    test('builds a sales-only URL using the same compressed event bundle', () {
      final String url = SharedEventBundle.buildSellerUrl(
        baseUri: Uri.parse('https://example.github.io/EPC-QR-CODE/'),
        begunstigde: beneficiary,
        event: event,
        priceCards: cards,
      );
      final Uri sellerUri = Uri.parse(url);

      expect(sellerUri.path, '/EPC-QR-CODE/');
      expect(sellerUri.query, isEmpty);
      expect(sellerUri.fragment.startsWith('/?sell='), isTrue);
      final String encodedToken = Uri.splitQueryString(
        sellerUri.fragment.substring(2),
      )['sell']!;
      final SharedEventBundle decoded =
          SharedEventBundle.fromToken(encodedToken);
      expect(decoded.begunstigde.iban, beneficiary.iban);
      expect(decoded.event.id, event.id);
      expect(decoded.priceCards.length, cards.length);
    });

    test('rejects invalid IBANs in imported data', () {
      final SharedEventBundle invalid = SharedEventBundle(
        begunstigde: Begunstigde(
          id: 'bad-beneficiary',
          naam: 'Ongeldig',
          iban: 'BE00000000000000',
        ),
        event: Event(
          id: 'event-bad',
          begunstigdeIban: 'BE00000000000000',
          naam: 'Test',
          mededeling: '',
          createdAt: DateTime.utc(2026),
        ),
        priceCards: const <PriceCard>[],
      );

      expect(
        () => SharedEventBundle.buildShareUrl(
          baseUri: Uri.parse('https://example.github.io/EPC-QR-CODE/'),
          begunstigde: invalid.begunstigde,
          event: invalid.event,
          priceCards: invalid.priceCards,
        ),
        throwsFormatException,
      );
    });
  });
}
