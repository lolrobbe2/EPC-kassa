import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:epc_qr_code/models/begunstigde.dart';
import 'package:epc_qr_code/models/event.dart';
import 'package:epc_qr_code/models/transaction_entry.dart';
import 'package:epc_qr_code/utils/epc_qr_payload.dart';

void main() {
  const Begunstigde begunstigde = Begunstigde(
    id: 'beneficiary-1',
    naam: 'Voorbeeld Begunstigde',
    iban: 'BE71096123456769',
    bic: 'GEBABEBB',
  );

  final Event event = Event(
    id: 'event-1',
    begunstigdeIban: 'BE71096123456769',
    naam: 'Zomerfeest',
    mededeling: '+++123/4567/89012+++',
    createdAt: DateTime.utc(2026, 12, 20),
  );

  test('builds EPC V2 payload with BIC, amount and unstructured reference', () {
    final String payload = EpcQrPayload.build(
      begunstigde: begunstigde,
      event: event,
      amountCents: 2575,
    );

    expect(
      payload.split('\n'),
      <String>[
        'BCD',
        '002',
        '1',
        'SCT',
        'GEBABEBB',
        'Voorbeeld Begunstigde',
        'BE71096123456769',
        'EUR25.75',
        '',
        '',
        '+++123/4567/89012+++',
      ],
    );
    expect(utf8.encode(payload).length, lessThanOrEqualTo(331));
  });

  test('keeps the BIC field empty when no BIC is set', () {
    const Begunstigde beneficiaryWithoutBic = Begunstigde(
      id: 'beneficiary-2',
      naam: 'Voorbeeld Begunstigde',
      iban: 'BE71096123456769',
    );

    final String payload = EpcQrPayload.build(
      begunstigde: beneficiaryWithoutBic,
      event: event,
      amountCents: 100,
    );

    expect(payload.split('\n')[4], isEmpty);
  });

  test('rejects a missing or invalid IBAN', () {
    const Begunstigde invalidBeneficiary = Begunstigde(
      id: 'beneficiary-3',
      naam: 'Voorbeeld Begunstigde',
      iban: 'BE71096123456760',
    );

    expect(
      () => EpcQrPayload.build(
        begunstigde: invalidBeneficiary,
        event: event,
        amountCents: 100,
      ),
      throwsFormatException,
    );
  });

  test('rejects zero amount', () {
    expect(
      () => EpcQrPayload.build(
        begunstigde: begunstigde,
        event: event,
        amountCents: 0,
      ),
      throwsFormatException,
    );
  });

  test('keeps old transaction records readable and gives each a group id', () {
    final TransactionEntry entry = TransactionEntry.fromJson(
      <String, dynamic>{
        'id': 'legacy-line-1',
        'eventId': 'event-1',
        'priceCardId': 'ticket-1',
        'quantity': 2,
        'createdAt': '2026-12-20T10:00:00.000Z',
      },
    );

    expect(entry.transactionId, 'legacy-line-1');
  });
}
