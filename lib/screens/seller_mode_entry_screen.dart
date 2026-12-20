import 'package:flutter/material.dart';

import '../repositories/app_repositories.dart';
import '../utils/shared_event_bundle.dart';
import 'event_price_list_screen.dart';

const Color _sellerGreen = Color(0xFF245B4B);

/// Loads the shared event once and opens the restricted sales-only screen.
/// The event, beneficiary and price cards are imported idempotently; no
/// transaction history is part of the shared bundle.
class SellerModeEntryScreen extends StatefulWidget {
  const SellerModeEntryScreen({
    required this.repositories,
    this.bundle,
    this.errorMessage,
    super.key,
  });

  final AppRepositories repositories;
  final SharedEventBundle? bundle;
  final String? errorMessage;

  @override
  State<SellerModeEntryScreen> createState() =>
      _SellerModeEntryScreenState();
}

class _SellerModeEntryScreenState extends State<SellerModeEntryScreen> {
  bool _isPreparing = true;
  SharedEventImportResult? _importResult;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _prepareSellerMode();
  }

  Future<void> _prepareSellerMode() async {
    final SharedEventBundle? bundle = widget.bundle;
    if (bundle == null) {
      if (mounted) {
        setState(() {
          _isPreparing = false;
          _errorMessage = widget.errorMessage ??
              'Deze verkooplink bevat geen geldige evenementgegevens.';
        });
      }
      return;
    }

    try {
      final SharedEventImportResult result =
          await bundle.importInto(widget.repositories);
      if (!mounted) {
        return;
      }
      setState(() {
        _importResult = result;
        _isPreparing = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _errorMessage = error is FormatException
            ? error.message
            : 'De verkoopgegevens konden niet geladen worden.';
        _isPreparing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isPreparing) {
      return const Scaffold(
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                CircularProgressIndicator(color: _sellerGreen),
                SizedBox(height: 16),
                Text('Verkoopomgeving laden…'),
              ],
            ),
          ),
        ),
      );
    }

    final SharedEventImportResult? result = _importResult;
    if (result != null) {
      return EventPriceListScreen(
        event: result.event,
        begunstigde: result.begunstigde,
        repositories: widget.repositories,
        salesOnly: true,
      );
    }

    return _SellerMessageScreen(
      title: 'Verkooplink niet beschikbaar',
      message: _errorMessage ?? 'De verkoopomgeving kon niet worden geopend.',
      icon: Icons.error_outline_rounded,
    );
  }
}

class _SellerMessageScreen extends StatelessWidget {
  const _SellerMessageScreen({
    required this.title,
    required this.message,
    required this.icon,
  });

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(icon, size: 44, color: _sellerGreen),
                      const SizedBox(height: 18),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
