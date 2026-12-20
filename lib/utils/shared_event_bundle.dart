import 'dart:convert';

import 'package:archive/archive.dart';

import '../models/begunstigde.dart';
import '../models/event.dart';
import '../models/price_card.dart';
import '../repositories/app_repositories.dart';
import '../repositories/begunstigde_repository.dart';
import 'payment_identifier_validator.dart';

/// Data shared between devices for one event.
///
/// Transaction history is deliberately not part of this model or its JSON
/// representation. The QR contains a GitHub Pages URL with this compact data
/// in its URL fragment, so the receiving phone can import it in Chrome.
class SharedEventBundle {
  const SharedEventBundle({
    required this.begunstigde,
    required this.event,
    required this.priceCards,
  });

  static const int schemaVersion = 1;

  /// Keeps the QR below the practical byte-mode capacity of a version-40 QR
  /// code at error-correction level M, leaving some room for URL overhead.
  static const int maxQrUrlBytes = 2200;
  static const int maxDecodedPayloadBytes = 16 * 1024;
  static const int maxPriceCards = 100;
  static const String _compressedTokenPrefix = 'z1.';

  final Begunstigde begunstigde;
  final Event event;
  final List<PriceCard> priceCards;

  /// Builds a URL that can be shown as a QR on a PC and opened on a phone.
  /// GitHub Pages must already be deployed over HTTPS; localhost URLs are not
  /// useful to a second device on the network.
  static String buildShareUrl({
    required Uri baseUri,
    required Begunstigde begunstigde,
    required Event event,
    required List<PriceCard> priceCards,
  }) {
    return _buildModeUrl(
      baseUri: baseUri,
      begunstigde: begunstigde,
      event: event,
      priceCards: priceCards,
      modeParameter: 'share',
    );
  }

  /// Builds a link that opens the restricted sales-only screen directly.
  /// It carries the same compressed, transaction-free bundle as a normal
  /// share link, but selects the sales-only experience on the receiving device.
  static String buildSellerUrl({
    required Uri baseUri,
    required Begunstigde begunstigde,
    required Event event,
    required List<PriceCard> priceCards,
  }) {
    return _buildModeUrl(
      baseUri: baseUri,
      begunstigde: begunstigde,
      event: event,
      priceCards: priceCards,
      modeParameter: 'sell',
    );
  }

  static String _buildModeUrl({
    required Uri baseUri,
    required Begunstigde begunstigde,
    required Event event,
    required List<PriceCard> priceCards,
    required String modeParameter,
  }) {
    if (baseUri.scheme != 'https' ||
        baseUri.host.isEmpty ||
        baseUri.host == 'localhost' ||
        baseUri.host == '127.0.0.1') {
      throw const FormatException(
        'Deel- en verkooplinks werken via de gepubliceerde HTTPS-versie van GitHub Pages. Deploy de app eerst en maak daarna de link.',
      );
    }

    final SharedEventBundle bundle = SharedEventBundle(
      begunstigde: begunstigde,
      event: event,
      priceCards: List<PriceCard>.unmodifiable(priceCards),
    );
    bundle._validate();

    final String token = bundle.encodeToken();
    final Uri shareUri = Uri(
      scheme: baseUri.scheme,
      host: baseUri.host,
      port: baseUri.hasPort ? baseUri.port : null,
      path: baseUri.path.isEmpty ? '/' : baseUri.path,
      // Keep transfer data in the URL fragment. Browsers do not send a
      // fragment to GitHub Pages in the HTTP request.
      fragment: '/?$modeParameter=$token',
    );
    final String url = shareUri.toString();

    if (utf8.encode(url).length > maxQrUrlBytes) {
      throw const FormatException(
        'Deze link bevat te veel gegevens. Verkort de beschrijvingen of deel minder prijskaarten per evenement.',
      );
    }

    return url;
  }

  /// Compact, URL-safe representation used by the share QR.
  String encodeToken() {
    final Map<String, dynamic> payload = <String, dynamic>{
      'v': schemaVersion,
      'b': <String, dynamic>{
        'i': begunstigde.id,
        'n': begunstigde.naam,
        'a': PaymentIdentifierValidator.normalize(begunstigde.iban ?? ''),
        if (begunstigde.bic != null && begunstigde.bic!.isNotEmpty)
          'c': PaymentIdentifierValidator.normalize(begunstigde.bic!),
      },
      'e': <String, dynamic>{
        'i': event.id,
        'n': event.naam,
        'm': event.mededeling,
        't': event.createdAt.toIso8601String(),
      },
      'p': priceCards
          .map(
            (PriceCard card) => <String, dynamic>{
              'i': card.id,
              'n': card.naam,
              'c': card.unitPriceCents,
              if (card.description.isNotEmpty) 'd': card.description,
            },
          )
          .toList(),
    };

    final List<int> jsonBytes = utf8.encode(jsonEncode(payload));
    final String plainToken = _encodeBase64Url(jsonBytes);

    // Compress the JSON before base64url encoding. The z1. marker separates
    // compressed tokens from legacy v1 tokens, which were plain base64url.
    // Keep the plain representation when compression would make it longer.
    final List<int> compressedBytes =
        ZLibEncoder().encode(jsonBytes, level: 9);
    final String compressedToken =
        '$_compressedTokenPrefix${_encodeBase64Url(compressedBytes)}';

    return compressedToken.length < plainToken.length
        ? compressedToken
        : plainToken;
  }

  factory SharedEventBundle.fromToken(String token) {
    if (token.isEmpty || token.length > maxQrUrlBytes) {
      throw const FormatException('De deelcode is ongeldig of te groot.');
    }

    try {
      final bool isCompressed = token.startsWith(_compressedTokenPrefix);
      final String encodedBytes = isCompressed
          ? token.substring(_compressedTokenPrefix.length)
          : token;
      final List<int> tokenBytes =
          base64Url.decode(base64Url.normalize(encodedBytes));
      final List<int> bytes = isCompressed
          ? ZLibDecoder().decodeBytes(
              tokenBytes,
              verify: true,
              throwOnError: true,
              maxOutputSize: maxDecodedPayloadBytes,
            )
          : tokenBytes;

      if (bytes.length > maxDecodedPayloadBytes) {
        throw const FormatException('De deelcode bevat te veel gegevens.');
      }

      final dynamic decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('De deelcode heeft een ongeldig formaat.');
      }
      if (decoded['v'] != schemaVersion) {
        throw const FormatException(
          'Deze deelcode is van een niet-ondersteunde versie.',
        );
      }

      final dynamic beneficiaryData = decoded['b'];
      final dynamic eventData = decoded['e'];
      final dynamic priceCardData = decoded['p'];
      if (beneficiaryData is! Map<String, dynamic> ||
          eventData is! Map<String, dynamic> ||
          priceCardData is! List<dynamic>) {
        throw const FormatException('De deelcode is onvolledig.');
      }
      if (priceCardData.length > maxPriceCards) {
        throw const FormatException(
          'De deelcode bevat te veel prijskaarten.',
        );
      }

      final String beneficiaryId = _readString(beneficiaryData, 'i');
      final String beneficiaryName = _readString(beneficiaryData, 'n');
      final String iban = _readString(beneficiaryData, 'a');
      final String bic = _readOptionalString(beneficiaryData, 'c');

      final Begunstigde beneficiary = Begunstigde(
        id: beneficiaryId,
        naam: beneficiaryName,
        iban: iban,
        bic: bic.isEmpty ? null : bic,
      );

      final Event sharedEvent = Event(
        id: _readString(eventData, 'i'),
        begunstigdeIban: iban,
        naam: _readString(eventData, 'n'),
        mededeling: _readOptionalString(eventData, 'm'),
        createdAt: DateTime.parse(_readString(eventData, 't')),
      );

      final List<PriceCard> sharedPriceCards = <PriceCard>[];
      for (final dynamic item in priceCardData) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException('Een prijskaart in de deelcode is ongeldig.');
        }
        final dynamic centsValue = item['c'];
        if (centsValue is! int) {
          throw const FormatException('Een prijs in de deelcode is ongeldig.');
        }
        sharedPriceCards.add(
          PriceCard(
            id: _readString(item, 'i'),
            eventId: sharedEvent.id,
            naam: _readString(item, 'n'),
            unitPriceCents: centsValue,
            description: _readOptionalString(item, 'd'),
          ),
        );
      }

      final SharedEventBundle bundle = SharedEventBundle(
        begunstigde: beneficiary,
        event: sharedEvent,
        priceCards: List<PriceCard>.unmodifiable(sharedPriceCards),
      );
      bundle._validate();
      return bundle;
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException(
        'De deelcode kan niet gelezen worden. Vraag om een nieuwe QR-code.',
      );
    }
  }

  Future<SharedEventImportResult> importInto(
    AppRepositories repositories,
  ) async {
    _validate();
    final String normalizedIban =
        PaymentIdentifierValidator.normalize(begunstigde.iban!);

    // Match the beneficiary by IBAN. Keep the receiver's local ID if it
    // already exists, but update the shared name and optional BIC.
    final Begunstigde? currentBeneficiary =
        await repositories.begunstigden.getByIban(normalizedIban);
    final Begunstigde importedBeneficiary = Begunstigde(
      id: currentBeneficiary?.id ?? begunstigde.id,
      naam: begunstigde.naam,
      iban: normalizedIban,
      bic: begunstigde.bic ?? currentBeneficiary?.bic,
    );

    final List<Begunstigde> allBeneficiaries =
        await repositories.begunstigden.getAll();
    if (currentBeneficiary == null) {
      await repositories.begunstigden.add(importedBeneficiary);
    } else {
      await repositories.begunstigden.replaceAll(
        allBeneficiaries.map((Begunstigde item) {
          return item.id == currentBeneficiary.id
              ? importedBeneficiary
              : item;
        }),
      );
    }

    // Event IDs make repeated imports idempotent. In the unlikely case that
    // an ID is already used by another beneficiary, derive a stable ID from
    // the beneficiary IBAN instead of overwriting unrelated local data.
    final List<Event> allEvents = List<Event>.from(
      await repositories.events.getAll(),
    );
    String targetEventId = event.id;
    final bool eventIdUsedByOtherBeneficiary = allEvents.any(
      (Event item) =>
          item.id == event.id &&
          _normalizeIban(item.begunstigdeIban ?? '') != normalizedIban,
    );
    if (eventIdUsedByOtherBeneficiary) {
      final String ibanSuffix = base64Url
          .encode(utf8.encode(normalizedIban))
          .replaceAll('=', '');
      targetEventId = '${event.id}-shared-$ibanSuffix';
    }

    final Event importedEvent = Event(
      id: targetEventId,
      begunstigdeIban: normalizedIban,
      naam: event.naam,
      mededeling: event.mededeling,
      createdAt: event.createdAt,
    );
    final int existingEventIndex = allEvents.indexWhere(
      (Event item) => item.id == targetEventId,
    );
    final bool eventWasUpdated = existingEventIndex >= 0;
    if (eventWasUpdated) {
      allEvents[existingEventIndex] = importedEvent;
      await repositories.events.replaceAll(allEvents);
    } else {
      await repositories.events.add(importedEvent);
    }

    // Merge the cards for this event by stable ID. Existing cards for other
    // events are never overwritten. Existing transaction rows are untouched.
    final List<PriceCard> allCards = List<PriceCard>.from(
      await repositories.priceCards.getAll(),
    );
    int addedCards = 0;
    int updatedCards = 0;
    for (final PriceCard card in priceCards) {
      final bool idUsedByOtherEvent = allCards.any(
        (PriceCard item) =>
            item.id == card.id && item.eventId != targetEventId,
      );
      final String targetCardId = idUsedByOtherEvent
          ? '${card.id}-shared-$targetEventId'
          : card.id;
      final int existingCardIndex = allCards.indexWhere(
        (PriceCard item) =>
            item.id == targetCardId && item.eventId == targetEventId,
      );
      final PriceCard importedCard = PriceCard(
        id: targetCardId,
        eventId: targetEventId,
        naam: card.naam,
        unitPriceCents: card.unitPriceCents,
        description: card.description,
      );

      if (existingCardIndex >= 0) {
        allCards[existingCardIndex] = importedCard;
        updatedCards++;
      } else {
        allCards.add(importedCard);
        addedCards++;
      }
    }
    if (priceCards.isNotEmpty) {
      await repositories.priceCards.replaceAll(allCards);
    }

    // No calls are made to repositories.transactions: transaction history is
    // local to each device and is deliberately never imported or overwritten.
    return SharedEventImportResult(
      begunstigde: importedBeneficiary,
      event: importedEvent,
      addedPriceCards: addedCards,
      updatedPriceCards: updatedCards,
      updatedExistingBeneficiary: currentBeneficiary != null,
      updatedExistingEvent: eventWasUpdated,
    );
  }

  void _validate() {
    if (begunstigde.id.trim().isEmpty ||
        begunstigde.naam.trim().isEmpty ||
        begunstigde.naam.runes.length > 70) {
      throw const FormatException('De begunstigde in de deelcode is ongeldig.');
    }

    final String? ibanError =
        PaymentIdentifierValidator.validateIban(begunstigde.iban);
    if (ibanError != null) {
      throw FormatException('Het IBAN in de deelcode is ongeldig: $ibanError');
    }
    final String? bicError =
        PaymentIdentifierValidator.validateBic(begunstigde.bic);
    if (bicError != null) {
      throw FormatException('De BIC in de deelcode is ongeldig: $bicError');
    }

    if (event.id.trim().isEmpty ||
        event.naam.trim().isEmpty ||
        event.naam.runes.length > 100 ||
        event.mededeling.runes.length > 140 ||
        RegExp(r'[\r\n\x00-\x1F\x7F]').hasMatch(event.mededeling)) {
      throw const FormatException('Het evenement in de deelcode is ongeldig.');
    }

    if (priceCards.length > maxPriceCards) {
      throw const FormatException('Er zijn te veel prijskaarten om te delen.');
    }
    for (final PriceCard card in priceCards) {
      if (card.eventId != event.id ||
          card.id.trim().isEmpty ||
          card.naam.trim().isEmpty ||
          card.naam.runes.length > 70 ||
          card.description.runes.length > 160 ||
          card.unitPriceCents < 0 ||
          card.unitPriceCents > 99999999999) {
        throw const FormatException('Een prijskaart in de deelcode is ongeldig.');
      }
    }

    final String? eventIban = event.begunstigdeIban;
    if (eventIban == null ||
        _normalizeIban(eventIban) !=
            PaymentIdentifierValidator.normalize(begunstigde.iban!)) {
      throw const FormatException(
        'Het evenement is niet gekoppeld aan het IBAN van deze begunstigde.',
      );
    }
  }

  static String _encodeBase64Url(List<int> bytes) {
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  static String _readString(Map<String, dynamic> data, String key) {
    final dynamic value = data[key];
    if (value is! String || value.trim().isEmpty || value.length > 512) {
      throw FormatException('Het veld $key in de deelcode is ongeldig.');
    }
    return value;
  }

  static String _readOptionalString(Map<String, dynamic> data, String key) {
    final dynamic value = data[key];
    if (value == null) {
      return '';
    }
    if (value is! String || value.length > 512) {
      throw FormatException('Het veld $key in de deelcode is ongeldig.');
    }
    return value;
  }

  static String _normalizeIban(String value) {
    return BegunstigdeRepository.normalizeIban(value);
  }
}

class SharedEventImportResult {
  const SharedEventImportResult({
    required this.begunstigde,
    required this.event,
    required this.addedPriceCards,
    required this.updatedPriceCards,
    required this.updatedExistingBeneficiary,
    required this.updatedExistingEvent,
  });

  final Begunstigde begunstigde;
  final Event event;
  final int addedPriceCards;
  final int updatedPriceCards;
  final bool updatedExistingBeneficiary;
  final bool updatedExistingEvent;
}
