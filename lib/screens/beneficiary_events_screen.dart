import 'package:flutter/material.dart';

import '../models/begunstigde.dart';
import '../models/event.dart';
import '../models/price_card.dart';
import '../models/transaction_entry.dart';
import '../repositories/app_repositories.dart';
import '../utils/mededeling_date.dart';
import 'event_price_list_screen.dart';

const Color _forestGreen = Color(0xFF245B4B);

class BeneficiaryEventsScreen extends StatefulWidget {
  const BeneficiaryEventsScreen({
    required this.begunstigde,
    required this.repositories,
    super.key,
  });

  final Begunstigde begunstigde;
  final AppRepositories repositories;

  @override
  State<BeneficiaryEventsScreen> createState() =>
      _BeneficiaryEventsScreenState();
}

class _BeneficiaryEventsScreenState extends State<BeneficiaryEventsScreen> {
  late Future<List<Event>> _eventsFuture;

  @override
  void initState() {
    super.initState();
    _reloadEvents();
  }

  void _reloadEvents() {
    _eventsFuture = widget.repositories.events
        .getForBegunstigde(widget.begunstigde);
  }

  Future<void> _addEvent() async {
    final Event? created = await showDialog<Event>(
      context: context,
      builder: (BuildContext context) => _AddEventDialog(
        begunstigdeIban: widget.begunstigde.iban!,
      ),
    );
    if (created == null) {
      return;
    }

    try {
      await widget.repositories.events.add(created);
      if (!mounted) {
        return;
      }
      setState(_reloadEvents);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Evenement toegevoegd.')),
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Het evenement kon niet worden opgeslagen.')),
      );
    }
  }

  Future<void> _openEvent(Event event) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => EventPriceListScreen(
          event: event,
          begunstigde: widget.begunstigde,
          repositories: widget.repositories,
        ),
      ),
    );
    if (mounted) {
      setState(_reloadEvents);
    }
  }

  Future<void> _removeEvent(Event event) async {
    final List<PriceCard> cards =
        await widget.repositories.priceCards.getForEvent(event.id);
    final List<TransactionEntry> transactions =
        await widget.repositories.transactions.getForEvent(event.id);
    if (!mounted) {
      return;
    }

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Evenement verwijderen?'),
        content: Text(
          'Ook ${cards.length} prijskaart(en) en ${transactions.length} transactie(s) worden verwijderd.',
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

    try {
      await widget.repositories.deleteEvent(event.id);
      if (!mounted) {
        return;
      }
      setState(_reloadEvents);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Evenement verwijderd.')),
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Het evenement kon niet worden verwijderd.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.begunstigde.naam),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: widget.begunstigde.iban == null ? null : _addEvent,
        backgroundColor: _forestGreen,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Evenement toevoegen'),
      ),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: FutureBuilder<List<Event>>(
              future: _eventsFuture,
              builder: (
                BuildContext context,
                AsyncSnapshot<List<Event>> snapshot,
              ) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return const _EmptyEventsState(
                    icon: Icons.error_outline_rounded,
                    message: 'De evenementen konden niet geladen worden.',
                  );
                }

                final List<Event> events = snapshot.data ?? <Event>[];
                return ListView(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 112),
                  children: <Widget>[
                    Text(
                      'Evenementen',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.begunstigde.iban ??
                          'Voeg eerst een IBAN toe om evenementen te beheren.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 22),
                    if (events.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 72),
                        child: _EmptyEventsState(
                          icon: Icons.event_note_rounded,
                          message: 'Nog geen evenementen voor deze begunstigde.',
                        ),
                      )
                    else
                      ...events.map(
                        (Event event) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _EventCard(
                            event: event,
                            onTap: () => _openEvent(event),
                            onRemove: () => _removeEvent(event),
                          ),
                        ),
                      ),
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

class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.event,
    required this.onTap,
    required this.onRemove,
  });

  final Event event;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 15, 10, 15),
          child: Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F0E9),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.event_rounded,
                  color: _forestGreen,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      event.naam,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      event.mededeling,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Meer opties',
                onSelected: (String value) {
                  if (value == 'remove') {
                    onRemove();
                  }
                },
                itemBuilder: (BuildContext context) =>
                    <PopupMenuEntry<String>>[
                  const PopupMenuItem<String>(
                    value: 'remove',
                    child: Text('Verwijderen'),
                  ),
                ],
              ),
              const Icon(Icons.chevron_right_rounded, color: Color(0xFF78837D)),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddEventDialog extends StatefulWidget {
  const _AddEventDialog({
    required this.begunstigdeIban,
  });

  final String begunstigdeIban;

  @override
  State<_AddEventDialog> createState() => _AddEventDialogState();
}

class _AddEventDialogState extends State<_AddEventDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _communicationController =
      TextEditingController();
  bool _includeCurrentDate = false;

  @override
  void dispose() {
    _nameController.dispose();
    _communicationController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final DateTime createdAt = DateTime.now();
    final String mededeling = _includeCurrentDate
        ? appendDateToMededeling(_communicationController.text, createdAt)
        : _communicationController.text.trim();

    Navigator.of(context).pop(
      Event(
        id: createdAt.microsecondsSinceEpoch.toString(),
        begunstigdeIban: widget.begunstigdeIban,
        naam: _nameController.text.trim(),
        mededeling: mededeling,
        createdAt: createdAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Nieuw evenement'),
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
                  labelText: 'Naam evenement',
                  hintText: 'Bijvoorbeeld: Zomerfeest',
                ),
                validator: (String? value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Vul een naam in.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _communicationController,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Mededeling / betalingsreferentie',
                  hintText: '+++123/4567/89012+++',
                  helperText: 'Deze mededeling wordt gebruikt bij de betaling.',
                ),
                validator: (String? value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Vul een betalingsreferentie in.';
                  }
                  if (_includeCurrentDate &&
                      isBelgianStructuredCommunication(value)) {
                    return 'Een gestructureerde mededeling mag niet worden aangepast met een datum.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                value: _includeCurrentDate,
                onChanged: (bool? checked) {
                  setState(() {
                    _includeCurrentDate = checked ?? false;
                  });
                  _formKey.currentState?.validate();
                },
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Huidige datum toevoegen'),
                subtitle: Text(
                  _includeCurrentDate
                      ? 'Wordt bij opslaan toegevoegd als ${formatMededelingDate(DateTime.now())}.'
                      : 'Voeg de datum van vandaag achter de mededeling toe.',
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

class _EmptyEventsState extends StatelessWidget {
  const _EmptyEventsState({
    required this.icon,
    required this.message,
  });

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 36, color: const Color(0xFF789087)),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
