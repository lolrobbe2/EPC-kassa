import 'package:flutter/material.dart';

import '../models/begunstigde.dart';
import '../models/event.dart';
import '../repositories/app_repositories.dart';
import '../repositories/begunstigde_repository.dart';
import '../utils/payment_identifier_validator.dart';
import 'beneficiary_events_screen.dart';

const Color _forestGreen = Color(0xFF245B4B);
const Color _mutedGreen = Color(0xFFE8F0E9);

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    required this.repositories,
    super.key,
  });

  final AppRepositories repositories;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<Begunstigde>> _begunstigdenFuture;

  @override
  void initState() {
    super.initState();
    _reloadBegunstigden();
  }

  void _reloadBegunstigden() {
    _begunstigdenFuture = widget.repositories.begunstigden.getAll();
  }

  Future<void> _addBegunstigde() async {
    final Begunstigde? created = await showDialog<Begunstigde>(
      context: context,
      builder: (BuildContext context) {
        return _AddBegunstigdeDialog(
          repository: widget.repositories.begunstigden,
        );
      },
    );

    if (created == null) {
      return;
    }

    try {
      await widget.repositories.begunstigden.add(created);
      if (!mounted) {
        return;
      }

      setState(_reloadBegunstigden);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Begunstigde toegevoegd.')),
      );
    } catch (_) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('De begunstigde kon niet lokaal worden opgeslagen.'),
        ),
      );
    }
  }

  Future<void> _removeBegunstigde(Begunstigde begunstigde) async {
    final List<Event> relatedEvents = await widget.repositories.events
        .getForBegunstigde(begunstigde);

    int priceCardCount = 0;
    int transactionCount = 0;
    for (final Event event in relatedEvents) {
      final cards = await widget.repositories.priceCards.getForEvent(event.id);
      priceCardCount += cards.length;
      final transactions =
          await widget.repositories.transactions.getForEvent(event.id);
      transactionCount += transactions.length;
    }

    if (!mounted) {
      return;
    }

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Begunstigde verwijderen?'),
          content: Text(
            'Wil je ${begunstigde.naam} definitief verwijderen? '
            'Ook ${relatedEvents.length} evenement(en), $priceCardCount prijskaart(en) '
            'en $transactionCount transactie(s) worden verwijderd. Dit kan niet ongedaan worden gemaakt.',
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
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    try {
      await widget.repositories.deleteBegunstigde(begunstigde);
      if (!mounted) {
        return;
      }
      setState(_reloadBegunstigden);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Begunstigde en gekoppelde gegevens verwijderd.')),
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Verwijderen is niet gelukt.')),
      );
    }
  }

  Future<void> _openBegunstigde(Begunstigde begunstigde) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) {
          return BeneficiaryEventsScreen(
            begunstigde: begunstigde,
            repositories: widget.repositories,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 76,
        titleSpacing: 20,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFFE6EFE8),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.qr_code_2_rounded,
                color: _forestGreen,
                size: 23,
              ),
            ),
            const SizedBox(width: 11),
            const Text('EPC QR'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addBegunstigde,
        backgroundColor: _forestGreen,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Begunstigde toevoegen'),
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double width = constraints.maxWidth;
            final double horizontalPadding = width < 440
                ? 16
                : width < 760
                    ? 22
                    : width < 1200
                        ? 30
                        : 40;
            final int columnCount = width >= 1320
                ? 4
                : width >= 900
                    ? 3
                    : width >= 600
                        ? 2
                        : 1;
            final double cardHeight = width < 380 ? 176 : 164;

            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1440),
                child: FutureBuilder<List<Begunstigde>>(
                  future: _begunstigdenFuture,
                  builder: (
                    BuildContext context,
                    AsyncSnapshot<List<Begunstigde>> snapshot,
                  ) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                        child: CircularProgressIndicator(),
                      );
                    }

                    if (snapshot.hasError) {
                      return const _MessageState(
                        icon: Icons.error_outline_rounded,
                        message:
                            'De lokale gegevens konden niet geladen worden.',
                      );
                    }

                    final List<Begunstigde> items =
                        snapshot.data ?? <Begunstigde>[];

                    return CustomScrollView(
                      slivers: <Widget>[
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            horizontalPadding,
                            16,
                            horizontalPadding,
                            24,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: Text(
                              'Begunstigden',
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall,
                            ),
                          ),
                        ),
                        if (items.isEmpty)
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                horizontalPadding,
                                0,
                                horizontalPadding,
                                100,
                              ),
                              child: const _MessageState(
                                icon: Icons.people_outline_rounded,
                                message: 'Nog geen begunstigden.',
                              ),
                            ),
                          )
                        else
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              horizontalPadding,
                              0,
                              horizontalPadding,
                              108,
                            ),
                            sliver: SliverGrid(
                              delegate: SliverChildBuilderDelegate(
                                (BuildContext context, int index) {
                                  final Begunstigde begunstigde = items[index];
                                  return _BegunstigdeCard(
                                    begunstigde: begunstigde,
                                    onTap: () => _openBegunstigde(begunstigde),
                                    onRemove: () =>
                                        _removeBegunstigde(begunstigde),
                                  );
                                },
                                childCount: items.length,
                              ),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columnCount,
                                mainAxisExtent: cardHeight,
                                crossAxisSpacing: 16,
                                mainAxisSpacing: 16,
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BegunstigdeCard extends StatelessWidget {
  const _BegunstigdeCard({
    required this.begunstigde,
    required this.onTap,
    required this.onRemove,
  });

  final Begunstigde begunstigde;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  String _formatIban(String iban) {
    final List<String> groups = <String>[];
    for (int index = 0; index < iban.length; index += 4) {
      final int end = index + 4 < iban.length ? index + 4 : iban.length;
      groups.add(iban.substring(index, end));
    }
    return groups.join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final String trimmedName = begunstigde.naam.trim();
    final String initials = trimmedName.isEmpty
        ? '?'
        : trimmedName.substring(0, 1).toUpperCase();

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _mutedGreen,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      initials,
                      style: const TextStyle(
                        color: _forestGreen,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      begunstigde.naam,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontSize: 15,
                            height: 1.15,
                          ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Meer opties',
                    padding: EdgeInsets.zero,
                    onSelected: (String value) {
                      if (value == 'remove') {
                        onRemove();
                      }
                    },
                    itemBuilder: (BuildContext context) =>
                        <PopupMenuEntry<String>>[
                      const PopupMenuItem<String>(
                        value: 'remove',
                        child: Row(
                          children: <Widget>[
                            Icon(Icons.delete_outline_rounded, color: Color(0xFF9B3535)),
                            SizedBox(width: 10),
                            Text('Verwijderen'),
                          ],
                        ),
                      ),
                    ],
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(
                        Icons.more_vert_rounded,
                        color: Color(0xFF78837D),
                      ),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              if (begunstigde.iban != null)
                Text(
                  _formatIban(begunstigde.iban!),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  softWrap: true,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: const Color(0xFF46564E),
                        fontSize: 11.5,
                        letterSpacing: 0.2,
                        fontWeight: FontWeight.w600,
                      ),
                )
              else
                Text(
                  'IBAN ontbreekt · oudere BIC-vermelding',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: const Color(0xFF9A6A32),
                        fontSize: 11.5,
                      ),
                ),
              if (begunstigde.bic != null && begunstigde.bic!.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  'BIC · ${begunstigde.bic}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF78837D),
                        fontSize: 10.5,
                      ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AddBegunstigdeDialog extends StatefulWidget {
  const _AddBegunstigdeDialog({
    required this.repository,
  });

  final BegunstigdeRepository repository;

  @override
  State<_AddBegunstigdeDialog> createState() => _AddBegunstigdeDialogState();
}

class _AddBegunstigdeDialogState extends State<_AddBegunstigdeDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _ibanController = TextEditingController();
  final TextEditingController _bicController = TextEditingController();

  String? _duplicateIbanError;
  bool _isSaving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _ibanController.dispose();
    _bicController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving || !_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isSaving = true;
      _duplicateIbanError = null;
    });

    final String normalizedIban =
        PaymentIdentifierValidator.normalize(_ibanController.text);
    final String normalizedBic =
        PaymentIdentifierValidator.normalize(_bicController.text);

    try {
      final Begunstigde? existing =
          await widget.repository.getByIban(normalizedIban);

      if (!mounted) {
        return;
      }

      if (existing != null) {
        setState(() {
          _isSaving = false;
          _duplicateIbanError = 'Deze IBAN is al aan een begunstigde gekoppeld.';
        });
        _formKey.currentState!.validate();
        return;
      }

      final Begunstigde created = Begunstigde(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        naam: _nameController.text.trim(),
        iban: normalizedIban,
        bic: normalizedBic.isEmpty ? null : normalizedBic,
      );

      Navigator.of(context).pop(created);
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isSaving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('De bestaande begunstigden konden niet gecontroleerd worden.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Nieuwe begunstigde',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontSize: 23,
                      ),
                ),
                const SizedBox(height: 22),
                TextFormField(
                  controller: _nameController,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Naam',
                    hintText: 'Naam van de begunstigde',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                  validator: (String? value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Vul een naam in.';
                    }
                    if (value.trim().length > 70) {
                      return 'De naam mag maximaal 70 tekens bevatten.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _ibanController,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    labelText: 'IBAN *',
                    hintText: 'BE68 5390 0754 7034',
                    prefixIcon: Icon(Icons.account_balance_rounded),
                    helperText:
                        'IBAN wordt gebruikt om evenementen aan deze begunstigde te koppelen.',
                    helperMaxLines: 2,
                  ),
                  validator: (String? value) {
                    if (_duplicateIbanError != null) {
                      return _duplicateIbanError;
                    }
                    return PaymentIdentifierValidator.validateIban(value);
                  },
                  onChanged: (String value) {
                    if (_duplicateIbanError != null) {
                      setState(() {
                        _duplicateIbanError = null;
                      });
                      _formKey.currentState?.validate();
                    }
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _bicController,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    labelText: 'BIC (optioneel)',
                    hintText: 'GEBABEBB',
                    prefixIcon: Icon(Icons.business_outlined),
                    helperText:
                        'BIC identificeert de bank. IBAN blijft nodig voor een EPC-betaal QR-code.',
                    helperMaxLines: 2,
                  ),
                  validator: (String? value) {
                    if (value == null || value.trim().isEmpty) {
                      return null;
                    }
                    return PaymentIdentifierValidator.validateBic(value);
                  },
                ),
                const SizedBox(height: 10),
                Text(
                  'De controle verifieert de opbouw en controlegetallen, niet of de rekening bestaat of bij deze naam hoort.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF78837D),
                        height: 1.35,
                      ),
                ),
                const SizedBox(height: 26),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isSaving
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('Annuleren'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _isSaving ? null : _submit,
                        icon: _isSaving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check_rounded),
                        label: const Text('Opslaan'),
                      ),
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

class _MessageState extends StatelessWidget {
  const _MessageState({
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
            Icon(
              icon,
              size: 34,
              color: const Color(0xFF789087),
            ),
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
