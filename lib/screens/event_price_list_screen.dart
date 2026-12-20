import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/begunstigde.dart';
import '../models/event.dart';
import '../models/price_card.dart';
import '../models/transaction_entry.dart';
import '../repositories/app_repositories.dart';
import '../repositories/transaction_repository.dart';
import '../utils/epc_qr_payload.dart';
import '../utils/shared_event_bundle.dart';

String _newTransactionId() {
  final math.Random random = math.Random.secure();
  return List<int>.generate(16, (_) => random.nextInt(256))
      .map((int value) => value.toRadixString(16).padLeft(2, '0'))
      .join();
}

const Color _forestGreen = Color(0xFF245B4B);
const Color _ink = Color(0xFF1E302B);
const String _customTransactionPriceCardId = '__custom__';

class EventPriceListScreen extends StatefulWidget {
  const EventPriceListScreen({
    required this.event,
    required this.begunstigde,
    required this.repositories,
    this.salesOnly = false,
    super.key,
  });

  final Event event;
  final Begunstigde begunstigde;
  final AppRepositories repositories;
  final bool salesOnly;

  @override
  State<EventPriceListScreen> createState() => _EventPriceListScreenState();
}

class _EventPriceListScreenState extends State<EventPriceListScreen> {
  late Future<_EventPriceData> _dataFuture;
  final Map<String, int> _selectedQuantities = <String, int>{};
  List<PriceCard> _cachedCards = <PriceCard>[];
  bool _isGeneratingQr = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _dataFuture = _loadData();
  }

  Future<_EventPriceData> _loadData() async {
    final List<PriceCard> cards = await widget.repositories.priceCards
        .getForEvent(widget.event.id);
    _cachedCards = cards;

    final EventTransactionOverview overview =
        await widget.repositories.transactions.overviewForEvent(
      eventId: widget.event.id,
      priceCards: cards,
    );
    return _EventPriceData(cards: cards, overview: overview);
  }

  Future<void> _addPriceCard() async {
    final PriceCard? card = await showDialog<PriceCard>(
      context: context,
      builder: (BuildContext context) => const _PriceCardDialog(),
    );
    if (card == null) {
      return;
    }

    try {
      await widget.repositories.priceCards.add(
        PriceCard(
          id: card.id,
          eventId: widget.event.id,
          naam: card.naam,
          unitPriceCents: card.unitPriceCents,
          description: card.description,
        ),
      );
      if (!mounted) {
        return;
      }
      setState(_reload);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Prijskaart toegevoegd.')),
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('De prijskaart kon niet worden opgeslagen.')),
      );
    }
  }

  Future<void> _addCustomPrice() async {
    if (_isGeneratingQr) {
      return;
    }

    setState(() {
      _isGeneratingQr = true;
    });

    try {
      final int? amountCents = await showDialog<int>(
        context: context,
        builder: (BuildContext dialogContext) => const _CustomPriceDialog(),
      );
      if (amountCents == null || !mounted) {
        return;
      }

      // A custom payment is a standalone checkout: it bypasses the selected
      // price-card cart and immediately opens the payment QR preview.
      final PriceCard customCard = PriceCard(
        id: _customTransactionPriceCardId,
        eventId: widget.event.id,
        naam: 'Custom',
        unitPriceCents: amountCents,
      );
      final Map<String, int> quantities = <String, int>{
        _customTransactionPriceCardId: 1,
      };
      final String payload = EpcQrPayload.build(
        begunstigde: widget.begunstigde,
        event: widget.event,
        amountCents: amountCents,
      );

      final String transactionId = _newTransactionId();
      final TransactionEntry customEntry = TransactionEntry(
        id: '$transactionId-$_customTransactionPriceCardId',
        transactionId: transactionId,
        eventId: widget.event.id,
        priceCardId: _customTransactionPriceCardId,
        quantity: 1,
        priceCardName: 'Custom',
        unitPriceCents: amountCents,
      );

      final bool? shouldCommit = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext dialogContext) => _PaymentQrDialog(
          begunstigde: widget.begunstigde,
          event: widget.event,
          payload: payload,
          totalCents: amountCents,
          cards: <PriceCard>[customCard],
          quantities: quantities,
          formatMoney: _formatMoney,
        ),
      );

      if (!mounted || shouldCommit != true) {
        return;
      }

      // Only "Volgende transactie" commits this custom sale. Returning to the
      // quantity screen/cancelling the QR creates no transaction record.
      await widget.repositories.transactions.add(customEntry);
      if (!mounted) {
        return;
      }

      setState(_reload);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Custom transactie geregistreerd.')),
      );
    } on FormatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('De Custom transactie kon niet worden opgeslagen.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isGeneratingQr = false;
        });
      }
    }
  }

  void _changeQuantity(PriceCard card, int change) {
    final int current = _selectedQuantities[card.id] ?? 0;
    final int next = current + change;
    setState(() {
      if (next <= 0) {
        _selectedQuantities.remove(card.id);
      } else {
        _selectedQuantities[card.id] = next;
      }
    });
  }

  int get _selectedTotalQuantity {
    return _selectedQuantities.values.fold<int>(
      0,
      (int total, int quantity) => total + quantity,
    );
  }

  int get _selectedTotalCents {
    int total = 0;
    for (final MapEntry<String, int> selection
        in _selectedQuantities.entries) {
      for (final PriceCard card in _cachedCards) {
        if (card.id == selection.key) {
          total += card.unitPriceCents * selection.value;
          break;
        }
      }
    }
    return total;
  }

  Future<void> _makeQrCode(_EventPriceData data) async {
    if (_selectedQuantities.isEmpty) {
      return;
    }

    final List<PriceCard> selectedCards = data.cards
        .where(
          (PriceCard card) => (_selectedQuantities[card.id] ?? 0) > 0,
        )
        .toList();
    if (selectedCards.isEmpty) {
      return;
    }

    final Map<String, int> quantities = <String, int>{
      for (final PriceCard card in selectedCards)
        card.id: _selectedQuantities[card.id]!,
    };
    final int totalCents = selectedCards.fold<int>(
      0,
      (int total, PriceCard card) =>
          total + card.unitPriceCents * quantities[card.id]!,
    );

    final String payload = EpcQrPayload.build(
      begunstigde: widget.begunstigde,
      event: widget.event,
      amountCents: totalCents,
    );

    final String transactionId = _newTransactionId();
    final List<TransactionEntry> entries = selectedCards.map(
      (PriceCard card) {
        return TransactionEntry(
          id: '$transactionId-${card.id}',
          transactionId: transactionId,
          eventId: widget.event.id,
          priceCardId: card.id,
          quantity: quantities[card.id]!,
          priceCardName: card.naam,
          unitPriceCents: card.unitPriceCents,
        );
      },
    ).toList();

    // Generating the payment QR is a preview, not a committed sale. Keep the
    // selected quantities while the dialog is open so the seller can return
    // and adjust or cancel the checkout without leaving a transaction record.
    final bool? shouldCommit = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => _PaymentQrDialog(
        begunstigde: widget.begunstigde,
        event: widget.event,
        payload: payload,
        totalCents: totalCents,
        cards: selectedCards,
        quantities: quantities,
        formatMoney: _formatMoney,
      ),
    );

    if (!mounted || shouldCommit != true) {
      return;
    }

    // The seller commits the sale by choosing "Volgende transactie".
    await widget.repositories.transactions.addAll(entries);
    if (!mounted) {
      return;
    }

    setState(() {
      _selectedQuantities.clear();
      _reload();
    });
  }

  Future<void> _shareEvent() async {
    try {
      final List<PriceCard> cards = await widget.repositories.priceCards
          .getForEvent(widget.event.id);
      final String shareUrl = SharedEventBundle.buildShareUrl(
        baseUri: Uri.base,
        begunstigde: widget.begunstigde,
        event: widget.event,
        priceCards: cards,
      );
      final String sellerUrl = SharedEventBundle.buildSellerUrl(
        baseUri: Uri.base,
        begunstigde: widget.begunstigde,
        event: widget.event,
        priceCards: cards,
      );
      if (!mounted) {
        return;
      }

      await showDialog<void>(
        context: context,
        builder: (BuildContext dialogContext) => _ShareEventQrDialog(
          shareUrl: shareUrl,
          sellerUrl: sellerUrl,
          event: widget.event,
          begunstigde: widget.begunstigde,
          priceCardCount: cards.length,
        ),
      );
    } on FormatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('De deel-QR kon niet worden aangemaakt.'),
          ),
        );
      }
    }
  }

  Future<void> _removePriceCard(PriceCard card) async {
    final List<TransactionEntry> transactions =
        await widget.repositories.transactions.where(
      (TransactionEntry entry) => entry.priceCardId == card.id,
    );
    if (!mounted) {
      return;
    }

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Prijskaart verwijderen?'),
        content: Text(
          'Ook ${transactions.length} gekoppelde transactieregel(s) voor ${card.naam} worden verwijderd.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuleren'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF9B3535),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Verwijderen'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }

    await widget.repositories.deletePriceCard(card.id);
    if (mounted) {
      setState(() {
        _selectedQuantities.remove(card.id);
        _reload();
      });
    }
  }

  Future<void> _showTransactionOverview(_EventPriceData data) async {
    final List<TransactionEntry> entries =
        await widget.repositories.transactions.getForEvent(widget.event.id);
    if (!mounted) {
      return;
    }

    final Map<String, PriceCard> cardsById = <String, PriceCard>{
      for (final PriceCard card in data.cards) card.id: card,
    };
    final Map<String, List<TransactionEntry>> grouped =
        <String, List<TransactionEntry>>{};
    for (final TransactionEntry entry in entries) {
      grouped.putIfAbsent(entry.transactionId, () => <TransactionEntry>[])
          .add(entry);
    }

    final List<_TransactionHistoryItem> transactions = grouped.entries.map(
      (MapEntry<String, List<TransactionEntry>> group) {
        final List<_TransactionHistoryLine> lines = group.value.map(
          (TransactionEntry entry) => _TransactionHistoryLine(
            entry: entry,
            priceCard: cardsById[entry.priceCardId] ??
                (entry.priceCardName != null && entry.unitPriceCents != null
                    ? PriceCard(
                        id: entry.priceCardId,
                        eventId: entry.eventId,
                        naam: entry.priceCardName!,
                        unitPriceCents: entry.unitPriceCents!,
                        description: 'Eenmalige prijs',
                      )
                    : null),
          ),
        ).toList()
          ..sort((a, b) =>
              (a.entry.priceCardName ?? a.priceCard?.naam ?? '').compareTo(
                b.entry.priceCardName ?? b.priceCard?.naam ?? '',
              ));
        return _TransactionHistoryItem(
          transactionId: group.key,
          lines: lines,
        );
      },
    ).toList();

    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => _TransactionHistoryDialog(
        eventName: widget.event.naam,
        overview: data.overview,
        transactions: transactions,
        formatMoney: _formatMoney,
      ),
    );
  }

  Future<void> _resetTransactions() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Alle transacties resetten?'),
        content: const Text(
          'De verkochte aantallen en totalen van dit evenement worden op nul gezet. De prijskaarten blijven behouden.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuleren'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF9B3535),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Resetten'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }

    await widget.repositories.transactions.resetForEvent(widget.event.id);
    if (mounted) {
      setState(_reload);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Transacties gereset.')),
      );
    }
  }

  String _formatMoney(int cents) {
    final int euros = cents ~/ 100;
    final int remainder = cents.abs() % 100;
    final String decimals = remainder.toString().padLeft(2, '0');
    return '€$euros,$decimals';
  }

  Widget? _buildTransactionBar() {
    if (_selectedQuantities.isEmpty) {
      return null;
    }

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: const Border(
            top: BorderSide(color: Color(0xFFE4EAE4)),
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final Widget total = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  '$_selectedTotalQuantity stuks geselecteerd',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF64756D),
                        fontWeight: FontWeight.w600,
                      ),
                ),
                Text(
                  _formatMoney(_selectedTotalCents),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: _forestGreen,
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ],
            );
            final Widget action = FilledButton.icon(
              onPressed: _isGeneratingQr
                  ? null
                  : () => _makeQrCodeFromCurrentData(),
              icon: _isGeneratingQr
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.qr_code_2_rounded),
              label: const Text('Maak QR-code'),
              style: FilledButton.styleFrom(
                backgroundColor: _forestGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
              ),
            );

            if (constraints.maxWidth < 440) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  total,
                  const SizedBox(height: 8),
                  action,
                ],
              );
            }

            return Row(
              children: <Widget>[
                Expanded(child: total),
                const SizedBox(width: 12),
                action,
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _makeQrCodeFromCurrentData() async {
    if (_isGeneratingQr || _selectedQuantities.isEmpty) {
      return;
    }

    setState(() {
      _isGeneratingQr = true;
    });

    try {
      final List<PriceCard> cards = await widget.repositories.priceCards
          .getForEvent(widget.event.id);
      final EventTransactionOverview overview =
          await widget.repositories.transactions.overviewForEvent(
        eventId: widget.event.id,
        priceCards: cards,
      );
      await _makeQrCode(_EventPriceData(cards: cards, overview: overview));
    } on FormatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('De transactie kon niet worden opgeslagen.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isGeneratingQr = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.event.naam,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        automaticallyImplyLeading: !widget.salesOnly,
        actions: <Widget>[
          IconButton(
            tooltip: 'Vrij bedrag toevoegen',
            onPressed: _isGeneratingQr ? null : _addCustomPrice,
            icon: _isGeneratingQr
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.euro_rounded),
          ),
          if (!widget.salesOnly) ...<Widget>[
            IconButton(
              tooltip: 'Deel evenement of maak een verkooplink',
              onPressed: _shareEvent,
              icon: const Icon(Icons.share_rounded),
            ),
            IconButton(
              tooltip: 'Prijskaart toevoegen',
              onPressed: _addPriceCard,
              icon: const Icon(Icons.add_box_outlined),
            ),
            IconButton(
              tooltip: 'Transacties resetten',
              onPressed: _resetTransactions,
              icon: const Icon(Icons.restart_alt_rounded),
            ),
          ],
          const SizedBox(width: 8),
        ],
      ),
      bottomNavigationBar: _buildTransactionBar(),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: FutureBuilder<_EventPriceData>(
              future: _dataFuture,
              builder: (
                BuildContext context,
                AsyncSnapshot<_EventPriceData> snapshot,
              ) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError || !snapshot.hasData) {
                  return const Center(
                    child: Text('De prijslijst kon niet geladen worden.'),
                  );
                }

                final _EventPriceData data = snapshot.data!;
                final Map<String, PriceCardTransactionSummary> summaries =
                    <String, PriceCardTransactionSummary>{
                  for (final PriceCardTransactionSummary summary
                      in data.overview.byPriceCard)
                    summary.priceCard.id: summary,
                };

                final bool isMobileLayout =
                    MediaQuery.sizeOf(context).width < 600;

                return ListView(
                  padding: EdgeInsets.fromLTRB(
                    isMobileLayout ? 12 : 18,
                    isMobileLayout ? 10 : 18,
                    isMobileLayout ? 12 : 18,
                    28,
                  ),
                  children: <Widget>[
                    if (isMobileLayout) ...<Widget>[
                      Row(
                        children: <Widget>[
                          const Icon(
                            Icons.account_balance_rounded,
                            size: 16,
                            color: Color(0xFF78837D),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              widget.begunstigde.naam,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: const Color(0xFF64756D),
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ] else
                      _EventHeader(
                        event: widget.event,
                        begunstigde: widget.begunstigde,
                      ),
                    if (!isMobileLayout && widget.salesOnly) ...<Widget>[
                      const SizedBox(height: 12),
                      const _SalesModeNotice(),
                    ],
                    if (!isMobileLayout && !widget.salesOnly) ...<Widget>[
                      const SizedBox(height: 18),
                      _OverviewCard(
                        overview: data.overview,
                        formatMoney: _formatMoney,
                        onTap: () => _showTransactionOverview(data),
                      ),
                      const SizedBox(height: 26),
                    ] else if (!isMobileLayout)
                      const SizedBox(height: 22),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            'Prijslijst',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        Text(
                          '${data.cards.length} types',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (data.cards.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 44),
                        child: _PriceEmptyState(salesOnly: widget.salesOnly),
                      )
                    else
                      ...data.cards.map((PriceCard card) {
                        final PriceCardTransactionSummary? summary =
                            summaries[card.id];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _PriceCardTile(
                            card: card,
                            quantitySold: summary?.quantity ?? 0,
                            subtotalCents: summary?.subtotalCents ?? 0,
                            selectedQuantity:
                                _selectedQuantities[card.id] ?? 0,
                            formatMoney: _formatMoney,
                            onQuantityChange: (int change) =>
                                _changeQuantity(card, change),
                            onRemove: () => _removePriceCard(card),
                            salesOnly: widget.salesOnly,
                          ),
                        );
                      }),
                    if (isMobileLayout) ...<Widget>[
                      const SizedBox(height: 4),
                      if (!widget.salesOnly) ...<Widget>[
                        _CompactOverviewTile(
                          overview: data.overview,
                          formatMoney: _formatMoney,
                          onTap: () => _showTransactionOverview(data),
                        ),
                        const SizedBox(height: 8),
                      ] else ...<Widget>[
                        const _CompactSalesModeNotice(),
                        const SizedBox(height: 8),
                      ],
                      _CompactEventDetails(
                        event: widget.event,
                        begunstigde: widget.begunstigde,
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _SalesModeNotice extends StatelessWidget {
  const _SalesModeNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF2EC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD8E6DA)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.lock_outline_rounded, color: _forestGreen, size: 19),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              'Verkoopmodus · Je kunt alleen transacties aanmaken. Verkopen worden lokaal op dit toestel opgeslagen en synchroniseren niet automatisch met de organisator.',
              style: TextStyle(
                color: _ink,
                fontSize: 12,
                height: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactOverviewTile extends StatelessWidget {
  const _CompactOverviewTile({
    required this.overview,
    required this.formatMoney,
    required this.onTap,
  });

  final EventTransactionOverview overview;
  final String Function(int cents) formatMoney;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      color: _forestGreen,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Text(
                      'TOTAAL GEREGISTREERD',
                      style: TextStyle(
                        color: Color(0xFFD8E8DD),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatMoney(overview.totalPriceCents),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${overview.transactionCount} transacties · ${overview.totalQuantity} stuks',
                      style: const TextStyle(
                        color: Color(0xFFD8E8DD),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.receipt_long_rounded,
                color: Color(0xFFD8E8DD),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactEventDetails extends StatelessWidget {
  const _CompactEventDetails({
    required this.event,
    required this.begunstigde,
  });

  final Event event;
  final Begunstigde begunstigde;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: const Color(0xFFF2F5F1),
      child: ExpansionTile(
        initiallyExpanded: false,
        dense: true,
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        leading: const Icon(
          Icons.info_outline_rounded,
          color: _forestGreen,
          size: 20,
        ),
        title: const Text(
          'Mededeling / betalingsreferentie',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          event.mededeling.trim().isEmpty
              ? 'Geen mededeling'
              : event.mededeling,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11),
        ),
        children: <Widget>[
          _PaymentInfoRow(
            label: 'Begunstigde',
            value: begunstigde.naam,
          ),
          if (begunstigde.iban != null)
            _PaymentInfoRow(
              label: 'IBAN',
              value: begunstigde.iban!,
            ),
          if (begunstigde.bic != null && begunstigde.bic!.isNotEmpty)
            _PaymentInfoRow(
              label: 'BIC',
              value: begunstigde.bic!,
            ),
          if (event.mededeling.trim().isNotEmpty)
            _PaymentInfoRow(
              label: 'Mededeling',
              value: event.mededeling,
            ),
        ],
      ),
    );
  }
}

class _CompactSalesModeNotice extends StatelessWidget {
  const _CompactSalesModeNotice();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: const Color(0xFFEAF2EC),
      child: ExpansionTile(
        initiallyExpanded: false,
        dense: true,
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        leading: const Icon(
          Icons.lock_outline_rounded,
          color: _forestGreen,
          size: 20,
        ),
        title: const Text(
          'Verkoopmodus',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        subtitle: const Text(
          'Alleen transacties registreren',
          style: TextStyle(fontSize: 11),
        ),
        children: const <Widget>[
          Text(
            'Je kunt alleen transacties aanmaken. Verkopen worden lokaal op dit toestel opgeslagen en synchroniseren niet automatisch met de organisator.',
            style: TextStyle(fontSize: 12, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _EventPriceData {
  const _EventPriceData({
    required this.cards,
    required this.overview,
  });

  final List<PriceCard> cards;
  final EventTransactionOverview overview;
}

class _EventHeader extends StatelessWidget {
  const _EventHeader({
    required this.event,
    required this.begunstigde,
  });

  final Event event;
  final Begunstigde begunstigde;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              begunstigde.naam,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            Text(
              event.naam,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: _ink,
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFFF2F5F1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'MEDEDELING / BETALINGSREFERENTIE',
                    style: TextStyle(
                      color: Color(0xFF78837D),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 5),
                  SelectableText(
                    event.mededeling,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.overview,
    required this.formatMoney,
    required this.onTap,
  });

  final EventTransactionOverview overview;
  final String Function(int cents) formatMoney;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: _forestGreen,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'TOTAAL GEREGISTREERD',
              style: TextStyle(
                color: Color(0xFFD8E8DD),
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              formatMoney(overview.totalPriceCents),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 26,
              runSpacing: 10,
              children: <Widget>[
                _OverviewMetric(
                  value: overview.totalQuantity.toString(),
                  label: 'Verkochte stuks',
                ),
                _OverviewMetric(
                  value: overview.transactionCount.toString(),
                  label: 'Transacties',
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.receipt_long_rounded,
                  color: Color(0xFFD8E8DD),
                  size: 16,
                ),
                SizedBox(width: 7),
                Text(
                  'Tik om transacties te bekijken',
                  style: TextStyle(
                    color: Color(0xFFD8E8DD),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(width: 5),
                Icon(
                  Icons.arrow_forward_rounded,
                  color: Color(0xFFD8E8DD),
                  size: 15,
                ),
              ],
            ),
          ],
          ),
        ),
      ),
    );
  }
}

class _OverviewMetric extends StatelessWidget {
  const _OverviewMetric({
    required this.value,
    required this.label,
  });

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(width: 7),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFFD8E8DD),
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

class _PriceCardTile extends StatelessWidget {
  const _PriceCardTile({
    required this.card,
    required this.quantitySold,
    required this.subtotalCents,
    required this.selectedQuantity,
    required this.formatMoney,
    required this.onQuantityChange,
    required this.onRemove,
    this.salesOnly = false,
  });

  final PriceCard card;
  final int quantitySold;
  final int subtotalCents;
  final int selectedQuantity;
  final String Function(int cents) formatMoney;
  final ValueChanged<int> onQuantityChange;
  final VoidCallback onRemove;
  final bool salesOnly;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onQuantityChange(1),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        card.naam,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (card.description.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 3),
                        Text(
                          card.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
                if (!salesOnly || card.id.startsWith('custom:'))
                  IconButton(
                    tooltip: card.id.startsWith('custom:')
                        ? 'Vrij bedrag verwijderen'
                        : 'Prijskaart verwijderen',
                    onPressed: onRemove,
                    icon: const Icon(Icons.close_rounded),
                    color: const Color(0xFF9B5555),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: <Widget>[
                Text(
                  '${formatMoney(card.unitPriceCents)} / stuk',
                  style: const TextStyle(
                    color: _forestGreen,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (!salesOnly)
                  Text(
                    '$quantitySold verkocht · ${formatMoney(subtotalCents)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
            const Divider(height: 22),
            Text(
              'Aantal deze transactie',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                IconButton.filledTonal(
                  tooltip: 'Eén minder',
                  onPressed: selectedQuantity > 0
                      ? () => onQuantityChange(-1)
                      : null,
                  icon: const Icon(Icons.remove_rounded),
                  visualDensity: VisualDensity.compact,
                ),
                Container(
                  constraints: const BoxConstraints(minWidth: 42),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    selectedQuantity.toString(),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
                IconButton.filled(
                  tooltip: 'Eén meer',
                  onPressed: () => onQuantityChange(1),
                  style: IconButton.styleFrom(
                    backgroundColor: _forestGreen,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.add_rounded),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ],
          ),
        ),
      ),
    );
  }
}

class _PriceCardDialog extends StatefulWidget {
  const _PriceCardDialog();

  @override
  State<_PriceCardDialog> createState() => _PriceCardDialogState();
}

class _PriceCardDialogState extends State<_PriceCardDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  int? _parsePriceCents(String input) {
    final String normalized = input.trim().replaceAll(',', '.');
    if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(normalized)) {
      return null;
    }

    final List<String> parts = normalized.split('.');
    final int euros = int.parse(parts[0]);
    final String centsPart = parts.length == 1
        ? '00'
        : parts[1].padRight(2, '0');
    return euros * 100 + int.parse(centsPart);
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final int cents = _parsePriceCents(_priceController.text)!;
    Navigator.of(context).pop(
      PriceCard(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        eventId: '',
        naam: _nameController.text.trim(),
        unitPriceCents: cents,
        description: _descriptionController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Nieuwe prijskaart'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextFormField(
                controller: _nameController,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Naam',
                  hintText: 'Bijvoorbeeld: Drankbon',
                ),
                validator: (String? value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Vul een naam in.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _priceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                decoration: const InputDecoration(
                  labelText: 'Prijs per stuk (€)',
                  hintText: '2,50',
                ),
                validator: (String? value) {
                  final int? cents = _parsePriceCents(value ?? '');
                  if (cents == null || cents <= 0) {
                    return 'Vul een geldige prijs groter dan nul in.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _descriptionController,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Omschrijving (optioneel)',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuleren'),
        ),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.check_rounded),
          label: const Text('Opslaan'),
        ),
      ],
    );
  }
}

class _CustomPriceDialog extends StatefulWidget {
  const _CustomPriceDialog();

  @override
  State<_CustomPriceDialog> createState() => _CustomPriceDialogState();
}

class _CustomPriceDialogState extends State<_CustomPriceDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _priceController = TextEditingController();

  @override
  void dispose() {
    _priceController.dispose();
    super.dispose();
  }

  int? _parsePriceCents(String input) {
    final String normalized = input.trim().replaceAll(',', '.');
    if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(normalized)) {
      return null;
    }

    final List<String> parts = normalized.split('.');
    final int euros = int.parse(parts[0]);
    final String centsPart = parts.length == 1
        ? '00'
        : parts[1].padRight(2, '0');
    return euros * 100 + int.parse(centsPart);
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    Navigator.of(context).pop(_parsePriceCents(_priceController.text)!);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Row(
        children: <Widget>[
          Icon(Icons.euro_rounded, color: _forestGreen),
          SizedBox(width: 10),
          Expanded(child: Text('Custom bedrag')),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextFormField(
                controller: _priceController,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                decoration: const InputDecoration(
                  labelText: 'Bedrag (€)',
                  hintText: '5,00',
                  prefixIcon: Icon(Icons.euro_rounded),
                ),
                validator: (String? value) {
                  final int? cents = _parsePriceCents(value ?? '');
                  if (cents == null || cents <= 0) {
                    return 'Vul een geldig bedrag groter dan nul in.';
                  }
                  return null;
                },
                onFieldSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 8),
              Text(
                'Na bevestigen verschijnt onmiddellijk de betaal-QR. De verkoop wordt pas opgeslagen bij “Volgende transactie”.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuleren'),
        ),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.qr_code_2_rounded),
          label: const Text('Maak QR-code'),
        ),
      ],
    );
  }
}

class _ShareEventQrDialog extends StatelessWidget {
  const _ShareEventQrDialog({
    required this.shareUrl,
    required this.sellerUrl,
    required this.event,
    required this.begunstigde,
    required this.priceCardCount,
  });

  final String shareUrl;
  final String sellerUrl;
  final Event event;
  final Begunstigde begunstigde;
  final int priceCardCount;

  Widget _buildCompactShareDialog(
    BuildContext context,
    Size viewport,
  ) {
    final double dialogWidth =
        (viewport.width - 24).clamp(0.0, 640.0).toDouble();
    final double dialogHeight =
        (viewport.height - 24).clamp(220.0, 900.0).toDouble();
    final double qrSize = math
        .min(dialogWidth - 64, dialogHeight * 0.39)
        .clamp(120.0, 245.0)
        .toDouble();

    String buildIframeCode() {
      final String title = event.naam
          .replaceAll('&', '&amp;')
          .replaceAll('"', '&quot;')
          .replaceAll('<', '&lt;')
          .replaceAll('>', '&gt;');
      return '<iframe src="$sellerUrl" title="$title" '
          'width="100%" height="760" '
          'style="border:0;border-radius:16px" loading="lazy"></iframe>';
    }

    Future<void> copyValue(
      String value,
      String confirmation,
    ) async {
      await Clipboard.setData(ClipboardData(text: value));
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(confirmation)),
      );
    }

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            children: <Widget>[
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        'Deel evenement',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              color: _ink,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        event.naam,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: _ink,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${begunstigde.naam} · $priceCardCount prijskaart(en)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(
                              color: const Color(0xFFE4EAE4),
                            ),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: SizedBox.square(
                            dimension: qrSize,
                            child: QrImageView(
                              data: shareUrl,
                              version: QrVersions.auto,
                              size: qrSize,
                              errorCorrectionLevel: QrErrorCorrectLevel.L,
                              backgroundColor: Colors.white,
                              gapless: true,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Scan met je telefoon om het evenement en de prijslijst te ontvangen.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFF64756D),
                          fontSize: 12,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Card(
                        margin: EdgeInsets.zero,
                        elevation: 0,
                        color: const Color(0xFFF4F6F3),
                        child: ExpansionTile(
                          initiallyExpanded: false,
                          tilePadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            12,
                            0,
                            12,
                            12,
                          ),
                          leading: const Icon(
                            Icons.info_outline_rounded,
                            color: _forestGreen,
                          ),
                          title: const Text(
                            'Wat wordt gedeeld?',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: const Text('Inhoud en privacy-informatie'),
                          children: <Widget>[
                            const Align(
                              alignment: Alignment.centerLeft,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text('• Begunstigde en IBAN'),
                                  Text('• Evenement en mededeling'),
                                  Text('• Alle prijskaarten en prijzen'),
                                  SizedBox(height: 6),
                                  Text(
                                    'Transactiegeschiedenis wordt niet gedeeld.',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    'De link is niet versleuteld en bevat het volledige IBAN. Deel hem alleen met de bedoelde ontvangers.',
                                    style: TextStyle(
                                      color: Color(0xFF8A5A24),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Card(
                        margin: EdgeInsets.zero,
                        elevation: 0,
                        color: const Color(0xFFF4F6F3),
                        child: ExpansionTile(
                          initiallyExpanded: false,
                          tilePadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            12,
                            0,
                            12,
                            12,
                          ),
                          leading: const Icon(
                            Icons.point_of_sale_rounded,
                            color: _forestGreen,
                          ),
                          title: const Text(
                            'Verkooplink en website-insluiting',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: const Text('Optioneel · alleen voor verkopers'),
                          children: <Widget>[
                            const Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Opent rechtstreeks het vereenvoudigde verkoopscherm. Begunstigden, evenementen en prijskaarten kunnen daar niet worden gewijzigd.',
                                style: TextStyle(fontSize: 12, height: 1.35),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: SelectableText(
                                sellerUrl,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: <Widget>[
                                OutlinedButton.icon(
                                  onPressed: () => copyValue(
                                    sellerUrl,
                                    'Verkooplink gekopieerd.',
                                  ),
                                  icon: const Icon(Icons.link_rounded),
                                  label: const Text('Kopieer verkooplink'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => copyValue(
                                    buildIframeCode(),
                                    'Embed-code gekopieerd.',
                                  ),
                                  icon: const Icon(Icons.code_rounded),
                                  label: const Text('Kopieer iframe-code'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => copyValue(
                        shareUrl,
                        'Deellink gekopieerd.',
                      ),
                      icon: const Icon(Icons.copy_rounded),
                      label: const Text('Kopieer link'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: FilledButton.styleFrom(
                      backgroundColor: _forestGreen,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Sluiten'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Size viewport = MediaQuery.of(context).size;
    if (viewport.width < 600 || viewport.height < 640) {
      return _buildCompactShareDialog(context, viewport);
    }
    final double dialogWidth =
        (viewport.width - 24).clamp(0.0, 640.0).toDouble();
    final double dialogHeight =
        (viewport.height - 32).clamp(180.0, 1000.0).toDouble();
    // Account for dialog padding (20 px each side) and the QR quiet-zone
    // container (16 px each side), so the QR always fits its real constraints.
    // A larger desktop QR makes dense, compressed share URLs easier to scan.
    final double qrSize =
        (dialogWidth - 72).clamp(96.0, 440.0).toDouble();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: SizedBox(
        width: dialogWidth,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: dialogHeight),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Deel evenement',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: _ink,
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  event.naam,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: _ink,
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$priceCardCount prijskaart(en) · ${begunstigde.naam}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 18),
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: const Color(0xFFE4EAE4)),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    // A tight square prevents QrImageView's internal
                    // LayoutBuilder from being queried for intrinsic sizes.
                    child: SizedBox.square(
                      dimension: qrSize,
                      child: QrImageView(
                        data: shareUrl,
                        version: QrVersions.auto,
                        size: qrSize,
                        errorCorrectionLevel: QrErrorCorrectLevel.L,
                        backgroundColor: Colors.white,
                        gapless: true,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Toon deze QR-code op je pc. Scan hem met de camera van je mobiele telefoon en open de link in Chrome.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F5F1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Wordt gedeeld',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      SizedBox(height: 5),
                      Text('• Begunstigde en IBAN'),
                      Text('• Evenement en mededeling'),
                      Text('• Alle prijskaarten en prijzen'),
                      SizedBox(height: 5),
                      Text(
                        'Transactiegeschiedenis wordt niet gedeeld.',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Let op: deel- en verkooplinks zijn niet versleuteld en bevatten het volledige IBAN. Deel ze alleen met de bedoelde ontvangers.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF8A5A24),
                      ),
                ),
                const Divider(height: 28),
                Text(
                  'Verkooplink (alleen transacties)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 5),
                const Text(
                  'Opent rechtstreeks een vereenvoudigd verkoopscherm. Prijskaarten, evenementen en begunstigden kunnen daar niet worden gewijzigd.',
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F5F1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: SelectableText(
                    sellerUrl,
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: sellerUrl));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Verkooplink gekopieerd.'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.link_rounded),
                      label: const Text('Kopieer verkooplink'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final String title = event.naam
                            .replaceAll('&', '&amp;')
                            .replaceAll('"', '&quot;')
                            .replaceAll('<', '&lt;')
                            .replaceAll('>', '&gt;');
                        final String iframeCode =
                            '<iframe src="$sellerUrl" title="$title" '
                            'width="100%" height="760" '
                            'style="border:0;border-radius:16px" loading="lazy"></iframe>';
                        await Clipboard.setData(
                          ClipboardData(text: iframeCode),
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Embed-code gekopieerd.'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.code_rounded),
                      label: const Text('Kopieer iframe-code'),
                    ),
                  ],
                ),
                const Divider(height: 28),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: shareUrl));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Deellink gekopieerd.'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy_rounded),
                      label: const Text('Kopieer link'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Sluiten'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PaymentQrDialog extends StatelessWidget {
  const _PaymentQrDialog({
    required this.begunstigde,
    required this.event,
    required this.payload,
    required this.totalCents,
    required this.cards,
    required this.quantities,
    required this.formatMoney,
  });

  final Begunstigde begunstigde;
  final Event event;
  final String payload;
  final int totalCents;
  final List<PriceCard> cards;
  final Map<String, int> quantities;
  final String Function(int cents) formatMoney;

  Widget _buildCompactPaymentDialog(
    BuildContext context,
    Size viewport,
  ) {
    final double dialogWidth =
        (viewport.width - 24).clamp(0.0, 560.0).toDouble();
    final double dialogHeight =
        (viewport.height - 24).clamp(220.0, 900.0).toDouble();
    final double qrSize = math
        .min(dialogWidth - 64, dialogHeight * 0.37)
        .clamp(120.0, 245.0)
        .toDouble();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            children: <Widget>[
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        'Betaal via QR-code',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        formatMoney(totalCents),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                              color: _forestGreen,
                              fontWeight: FontWeight.w900,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Betalen aan ${begunstigde.naam}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(
                              color: const Color(0xFFE4EAE4),
                            ),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: SizedBox.square(
                            dimension: qrSize,
                            child: QrImageView(
                              data: payload,
                              version: QrVersions.auto,
                              size: qrSize,
                              errorCorrectionLevel: QrErrorCorrectLevel.M,
                              backgroundColor: Colors.white,
                              gapless: true,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Laat de klant deze QR-code scannen met de bankapp.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFF64756D),
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Card(
                        margin: EdgeInsets.zero,
                        elevation: 0,
                        color: const Color(0xFFF4F6F3),
                        child: ExpansionTile(
                          initiallyExpanded: false,
                          tilePadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            12,
                            0,
                            12,
                            12,
                          ),
                          leading: const Icon(
                            Icons.account_balance_outlined,
                            color: _forestGreen,
                          ),
                          title: const Text(
                            'Betalingsgegevens',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: const Text('IBAN en mededeling controleren'),
                          children: <Widget>[
                            _PaymentInfoRow(
                              label: 'Begunstigde',
                              value: begunstigde.naam,
                            ),
                            _PaymentInfoRow(
                              label: 'IBAN',
                              value: begunstigde.iban ?? '',
                            ),
                            if (event.mededeling.trim().isNotEmpty)
                              _PaymentInfoRow(
                                label: 'Mededeling',
                                value: event.mededeling,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Card(
                        margin: EdgeInsets.zero,
                        elevation: 0,
                        color: const Color(0xFFF4F6F3),
                        child: ExpansionTile(
                          initiallyExpanded: false,
                          tilePadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            12,
                            0,
                            12,
                            12,
                          ),
                          leading: const Icon(
                            Icons.receipt_long_rounded,
                            color: _forestGreen,
                          ),
                          title: const Text(
                            'Overzicht bestelling',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text('${cards.length} soort(en) in deze transactie'),
                          children: <Widget>[
                            ...cards.map((PriceCard card) {
                              final int quantity = quantities[card.id] ?? 0;
                              final int subtotal = card.unitPriceCents * quantity;
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Text('$quantity × ${card.naam}'),
                                    ),
                                    Text(
                                      formatMoney(subtotal),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                            const SizedBox(height: 6),
                            Text(
                              'De verkoop wordt pas opgeslagen wanneer je op Volgende drukt.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).pop(false),
                      icon: const Icon(Icons.arrow_back_rounded, size: 18),
                      label: const Text('Terug'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _forestGreen,
                        side: const BorderSide(color: _forestGreen),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => Navigator.of(context).pop(true),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                      label: const Text('Volgende'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _forestGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        textStyle: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Size viewport = MediaQuery.of(context).size;
    if (viewport.width < 600 || viewport.height < 640) {
      return _buildCompactPaymentDialog(context, viewport);
    }
    final double dialogWidth =
        (viewport.width - 24).clamp(0.0, 560.0).toDouble();
    final double dialogHeight =
        (viewport.height - 32).clamp(180.0, 1000.0).toDouble();
    final double qrSize =
        (dialogWidth - 72).clamp(96.0, 360.0).toDouble();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: SizedBox(
        width: dialogWidth,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: dialogHeight),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Betaal via QR-code',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Text(
                  formatMoney(totalCents),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        color: _forestGreen,
                        fontWeight: FontWeight.w900,
                      ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Laat de klant deze QR-code scannen met de bankapp.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: const Color(0xFFE4EAE4)),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    // Keep the QR square tightly constrained. AlertDialog's
                    // intrinsic measurement must not reach QrImageView's
                    // internal LayoutBuilder.
                    child: SizedBox.square(
                      dimension: qrSize,
                      child: QrImageView(
                        data: payload,
                        version: QrVersions.auto,
                        size: qrSize,
                        errorCorrectionLevel: QrErrorCorrectLevel.M,
                        backgroundColor: Colors.white,
                        gapless: true,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _PaymentInfoRow(
                  label: 'Begunstigde',
                  value: begunstigde.naam,
                ),
                _PaymentInfoRow(
                  label: 'IBAN',
                  value: begunstigde.iban ?? '',
                ),
                if (event.mededeling.trim().isNotEmpty)
                  _PaymentInfoRow(
                    label: 'Mededeling',
                    value: event.mededeling,
                  ),
                const Divider(height: 24),
                Text(
                  'Overzicht',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 6),
                ...cards.map((PriceCard card) {
                  final int quantity = quantities[card.id] ?? 0;
                  final int subtotal = card.unitPriceCents * quantity;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text('$quantity × ${card.naam}'),
                        ),
                        Text(
                          formatMoney(subtotal),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 8),
                Text(
                  'Controleer het bedrag en de begunstigde in de bankapp. De verkoop wordt pas opgeslagen wanneer je op Volgende transactie drukt.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF68776F),
                      ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.arrow_back_rounded),
                    label: const Text('Terug naar aantallen'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _forestGreen,
                      side: const BorderSide(color: _forestGreen),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.of(context).pop(true),
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: const Text('Volgende transactie'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _forestGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PaymentInfoRow extends StatelessWidget {
  const _PaymentInfoRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: const Color(0xFF69786F),
                  ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PriceEmptyState extends StatelessWidget {
  const _PriceEmptyState({this.salesOnly = false});

  final bool salesOnly;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const Icon(
          Icons.sell_outlined,
          size: 38,
          color: Color(0xFF789087),
        ),
        const SizedBox(height: 12),
        Text(
          salesOnly
              ? 'Er zijn nog geen prijskaarten beschikbaar. Vraag de organisator om de prijslijst aan te vullen.'
              : 'Nog geen prijskaarten.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }
}


class _TransactionHistoryItem {
  const _TransactionHistoryItem({
    required this.transactionId,
    required this.lines,
  });

  final String transactionId;
  final List<_TransactionHistoryLine> lines;

  int get totalQuantity => lines.fold<int>(
        0,
        (int total, _TransactionHistoryLine line) =>
            total + line.entry.quantity,
      );

  int get totalPriceCents => lines.fold<int>(
        0,
        (int total, _TransactionHistoryLine line) =>
            total + line.subtotalCents,
      );
}

class _TransactionHistoryLine {
  const _TransactionHistoryLine({
    required this.entry,
    required this.priceCard,
  });

  final TransactionEntry entry;
  final PriceCard? priceCard;

  int get subtotalCents =>
      (entry.unitPriceCents ?? priceCard?.unitPriceCents ?? 0) *
      entry.quantity;
}

class _TransactionHistoryDialog extends StatelessWidget {
  const _TransactionHistoryDialog({
    required this.eventName,
    required this.overview,
    required this.transactions,
    required this.formatMoney,
  });

  final String eventName;
  final EventTransactionOverview overview;
  final List<_TransactionHistoryItem> transactions;
  final String Function(int cents) formatMoney;

  @override
  Widget build(BuildContext context) {
    final List<PriceCardTransactionSummary> soldCards = overview.byPriceCard
        .where((PriceCardTransactionSummary item) => item.quantity > 0)
        .toList();
    final double maxHeight = MediaQuery.sizeOf(context).height * 0.86;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 720,
          maxHeight: maxHeight,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Column(
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Transactieoverzicht',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                color: _ink,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          eventName,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: const Color(0xFF64756D),
                              ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sluiten',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView(
                  children: <Widget>[
                    Card(
                      color: const Color(0xFFEAF2EC),
                      elevation: 0,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const Text(
                              'TOTAAL GEREGISTREERD',
                              style: TextStyle(
                                color: Color(0xFF587064),
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.7,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              formatMoney(overview.totalPriceCents),
                              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                    color: _forestGreen,
                                    fontWeight: FontWeight.w900,
                                  ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 20,
                              runSpacing: 8,
                              children: <Widget>[
                                _HistoryMetric(
                                  label: 'Transacties',
                                  value: overview.transactionCount.toString(),
                                ),
                                _HistoryMetric(
                                  label: 'Verkochte stuks',
                                  value: overview.totalQuantity.toString(),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (soldCards.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 18),
                      Text(
                        'Per prijskaart',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 6),
                      ...soldCards.map((PriceCardTransactionSummary item) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  '${item.priceCard.naam} × ${item.quantity}',
                                  style: const TextStyle(
                                    color: _ink,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                formatMoney(item.subtotalCents),
                                style: const TextStyle(
                                  color: _ink,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                    const SizedBox(height: 18),
                    Text(
                      'Transacties (${transactions.length})',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 8),
                    if (transactions.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4F6F3),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Column(
                          children: <Widget>[
                            Icon(
                              Icons.receipt_long_outlined,
                              color: Color(0xFF84928A),
                              size: 30,
                            ),
                            SizedBox(height: 8),
                            Text('Er zijn nog geen transacties geregistreerd.'),
                          ],
                        ),
                      )
                    else
                      ...transactions.asMap().entries.map(
                        (MapEntry<int, _TransactionHistoryItem> indexed) {
                          final _TransactionHistoryItem transaction =
                              indexed.value;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 9),
                            child: ExpansionTile(
                              initiallyExpanded: indexed.key == 0,
                              tilePadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              childrenPadding: const EdgeInsets.fromLTRB(
                                14,
                                0,
                                14,
                                12,
                              ),
                              title: Text(
                                'Transactie ${indexed.key + 1}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                '${transaction.totalQuantity} stuks · ${transaction.lines.length} soorten',
                              ),
                              trailing: Text(
                                formatMoney(transaction.totalPriceCents),
                                style: const TextStyle(
                                  color: _forestGreen,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              children: transaction.lines.map(
                                (_TransactionHistoryLine line) {
                                  final String name = line.entry.priceCardName ??
                                      line.priceCard?.naam ??
                                      'Onbekende prijskaart';
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 5,
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        Expanded(
                                          child: Text(
                                            '${line.entry.quantity} × $name',
                                            style: const TextStyle(
                                              color: _ink,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          line.entry.unitPriceCents == null &&
                                                  line.priceCard == null
                                              ? 'Prijs onbekend'
                                              : formatMoney(line.subtotalCents),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ).toList(),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Sluiten'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryMetric extends StatelessWidget {
  const _HistoryMetric({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          value,
          style: const TextStyle(
            color: _ink,
            fontWeight: FontWeight.w900,
            fontSize: 15,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF587064),
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}
