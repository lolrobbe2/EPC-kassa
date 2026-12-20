# EPC QR Code — Flutter starter

Mobile-first Flutter web starter with JSON list repositories backed by browser `localStorage` through `shared_preferences`.

## Create the Flutter project in the current directory

```bash
flutter create --platforms=web --project-name=epc_qr_code .
flutter pub add shared_preferences
```

Copy this starter's `lib/` directory into the generated project, replacing the generated `lib/` directory, then run:

```bash
flutter pub get
flutter run -d chrome
```

## GitHub Pages build

For a repository named `epc-qr-code`, build with:

```bash
flutter build web --release --base-href "/epc-qr-code/"
```

Publish the contents of `build/web/` to GitHub Pages. For a user/organization site repository named `<owner>.github.io`, the base href is `/` instead.

## Data model

- `Begunstigde`: `id`, `naam`, `rootIdentifier`.
- `Event`: `id`, `begunstigdeId`, `naam`, `mededeling`, `createdAt`.
- `PriceCard`: `id`, `eventId`, `naam`, `unitPriceCents`, `description`.
- `TransactionEntry`: `id`, `eventId`, `priceCardId`, `quantity`, `createdAt`.

All foreign-key relationships are stored as IDs. Amounts are integer cents.

## Repository API

Every repository inherits these asynchronous operations from `LocalListRepository<T>`:

- `load()` — load persisted JSON data; called for every repository before `runApp`.
- `getAll()`, `where(...)`, `firstWhereOrNull(...)` — read operations.
- `add(...)`, `addAll(...)`, `replaceAll(...)`, `removeWhere(...)` — write operations.
- `flush()` — clear the in-memory list and remove that repository's local-storage key.

Specialized repositories add relationship queries, for example `getForBegunstigde`, `getForEvent`, and `getByRootIdentifier`.

`TransactionRepository.overviewForEvent(...)` computes quantity and subtotal per price card, total quantity, transaction-line count, and event total. `resetForEvent(eventId)` removes only the selected event's transactions.

## Important storage limitation

This is browser-local storage, not a shared database. Data stays in the browser profile and origin where it was entered. It does not automatically sync between a phone and a PC, between users, or between browsers. Browser storage can also be cleared by the user. Do not treat it as the sole store for critical financial or personal data.


## Small usage example

```dart
final Begunstigde begunstigde = Begunstigde(
  id: 'beneficiary-1',
  naam: 'Voorbeeldbegunstigde',
  rootIdentifier: 'ROOT-001',
);
await repositories.begunstigden.add(begunstigde);

final Event event = Event(
  id: 'event-1',
  begunstigdeId: begunstigde.id,
  naam: 'Zomerfeest',
  mededeling: '+++123/4567/89012+++',
  createdAt: DateTime.now(),
);
await repositories.events.add(event);

final PriceCard ticket = PriceCard(
  id: 'ticket-standard',
  eventId: event.id,
  naam: 'Standaardticket',
  unitPriceCents: 1250,
);
await repositories.priceCards.add(ticket);

await repositories.transactions.add(
  TransactionEntry(
    id: 'transaction-1',
    eventId: event.id,
    priceCardId: ticket.id,
    quantity: 2,
    createdAt: DateTime.now(),
  ),
);

final List<PriceCard> cards =
    await repositories.priceCards.getForEvent(event.id);
final EventTransactionOverview overview =
    await repositories.transactions.overviewForEvent(
  eventId: event.id,
  priceCards: cards,
);
// overview.totalPriceCents == 2500
// overview.totalQuantity == 2
// overview.transactionLineCount == 1

// Reset only this event's transaction records:
await repositories.transactions.resetForEvent(event.id);
```

In this starter, a **price card is the transaction type** (for example: standard ticket, child ticket, drink, or meal). Each transaction entry stores a quantity for one price card.
