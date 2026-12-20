import 'package:flutter/material.dart';

import '../models/begunstigde.dart';
import '../repositories/app_repositories.dart';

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
                color: Color(0xFF245B4B),
                size: 23,
              ),
            ),
            const SizedBox(width: 11),
            const Text('EPC QR'),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double horizontalPadding = constraints.maxWidth < 600
                ? 18
                : constraints.maxWidth < 1000
                    ? 28
                    : 36;

            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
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
                      return _MessageState(
                        icon: Icons.error_outline_rounded,
                        message: 'De lokale gegevens konden niet geladen worden.',
                      );
                    }

                    final List<Begunstigde> items =
                        snapshot.data ?? <Begunstigde>[];

                    if (items.isEmpty) {
                      return const _MessageState(
                        icon: Icons.people_outline_rounded,
                        message: 'Geen begunstigden beschikbaar.',
                      );
                    }

                    return CustomScrollView(
                      slivers: <Widget>[
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            horizontalPadding,
                            16,
                            horizontalPadding,
                            30,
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
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            horizontalPadding,
                            0,
                            horizontalPadding,
                            36,
                          ),
                          sliver: SliverGrid(
                            delegate: SliverChildBuilderDelegate(
                              (BuildContext context, int index) {
                                return _BegunstigdeCard(
                                  begunstigde: items[index],
                                );
                              },
                              childCount: items.length,
                            ),
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 390,
                              mainAxisExtent: 126,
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
  });

  final Begunstigde begunstigde;

  @override
  Widget build(BuildContext context) {
    final String initials = begunstigde.naam.trim().isEmpty
        ? '?'
        : begunstigde.naam.trim().substring(0, 1).toUpperCase();

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
        child: Row(
          children: <Widget>[
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFE8F0E9),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Text(
                initials,
                style: const TextStyle(
                  color: Color(0xFF245B4B),
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    begunstigde.naam,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontSize: 16,
                        ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    begunstigde.rootIdentifier,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: 12,
                          letterSpacing: 0.2,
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
