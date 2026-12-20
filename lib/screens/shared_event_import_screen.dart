// ignore: deprecated_member_use
import 'dart:html' as html;

import 'package:flutter/material.dart';

import '../repositories/app_repositories.dart';
import '../utils/shared_event_bundle.dart';
import 'event_price_list_screen.dart';
import 'home_screen.dart';

const Color _shareGreen = Color(0xFF245B4B);

class SharedEventImportScreen extends StatefulWidget {
  const SharedEventImportScreen({
    required this.repositories,
    this.bundle,
    this.errorMessage,
    super.key,
  });

  final AppRepositories repositories;
  final SharedEventBundle? bundle;
  final String? errorMessage;

  @override
  State<SharedEventImportScreen> createState() =>
      _SharedEventImportScreenState();
}

class _SharedEventImportScreenState extends State<SharedEventImportScreen> {
  bool _isImporting = false;
  SharedEventImportResult? _importResult;
  String? _importError;

  bool get _isMobileChrome {
    final String userAgent = html.window.navigator.userAgent;
    final bool isMobile = RegExp(
      r'Android|iPhone|iPad|iPod',
      caseSensitive: false,
    ).hasMatch(userAgent);
    final bool isChrome = RegExp(
      r'Chrome/|CriOS/',
      caseSensitive: false,
    ).hasMatch(userAgent);
    final bool isAlternativeBrowser = RegExp(
      r'EdgA?\/|EdgiOS\/|OPR\/|SamsungBrowser\/|DuckDuckGo/',
      caseSensitive: false,
    ).hasMatch(userAgent);
    return isMobile && isChrome && !isAlternativeBrowser;
  }

  Future<void> _import() async {
    final SharedEventBundle? bundle = widget.bundle;
    if (bundle == null || !_isMobileChrome || _isImporting) {
      return;
    }

    setState(() {
      _isImporting = true;
      _importError = null;
    });

    try {
      final SharedEventImportResult result =
          await bundle.importInto(widget.repositories);
      _removeShareParameterFromAddressBar();
      if (!mounted) {
        return;
      }
      setState(() {
        _importResult = result;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _importError = error is FormatException
            ? error.message
            : 'De gegevens konden niet worden geïmporteerd.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isImporting = false;
        });
      }
    }
  }

  void _removeShareParameterFromAddressBar() {
    final Uri currentUri = Uri.base;
    final Uri cleanUri = Uri(
      scheme: currentUri.scheme,
      userInfo: currentUri.userInfo,
      host: currentUri.host,
      port: currentUri.hasPort ? currentUri.port : null,
      path: currentUri.path,
      query: currentUri.hasQuery ? currentUri.query : null,
      fragment: '/',
    );
    html.window.history.replaceState(null, '', cleanUri.toString());
  }

  Future<void> _openPriceList(SharedEventImportResult result) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => EventPriceListScreen(
          event: result.event,
          begunstigde: result.begunstigde,
          repositories: widget.repositories,
        ),
      ),
    );
  }

  void _goToBeneficiaries() {
    Navigator.of(context).pushAndRemoveUntil<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            HomeScreen(repositories: widget.repositories),
      ),
      (Route<dynamic> route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final SharedEventBundle? bundle = widget.bundle;
    final SharedEventImportResult? imported = _importResult;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Evenement ontvangen'),
        leading: imported == null
            ? null
            : IconButton(
                tooltip: 'Begunstigden',
                onPressed: _goToBeneficiaries,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.all(20),
              shrinkWrap: true,
              children: <Widget>[
                if (imported != null)
                  _buildSuccess(imported)
                else if (bundle == null)
                  _buildInvalid()
                else
                  _buildPreview(bundle),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInvalid() {
    return _Panel(
      icon: Icons.qr_code_2_rounded,
      title: 'De deel-QR is ongeldig',
      description: widget.errorMessage ??
          'Deze QR-code bevat geen geldige evenementgegevens.',
      child: FilledButton(
        onPressed: _goToBeneficiaries,
        child: const Text('Naar begunstigden'),
      ),
    );
  }

  Widget _buildPreview(SharedEventBundle bundle) {
    return _Panel(
      icon: Icons.ios_share_rounded,
      title: 'Evenement importeren',
      description: 'Controleer de gegevens voordat je ze op deze telefoon opslaat.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _InfoBlock(
            title: 'Begunstigde',
            value: bundle.begunstigde.naam,
            secondary: bundle.begunstigde.iban,
          ),
          const SizedBox(height: 10),
          _InfoBlock(
            title: 'Evenement',
            value: bundle.event.naam,
            secondary: bundle.event.mededeling.isEmpty
                ? 'Geen mededeling'
                : bundle.event.mededeling,
          ),
          const SizedBox(height: 10),
          _InfoBlock(
            title: 'Prijslijst',
            value: '${bundle.priceCards.length} prijskaart(en)',
            secondary: bundle.priceCards.isEmpty
                ? 'Nog geen prijskaarten'
                : bundle.priceCards
                    .map((card) => '${card.naam} · ${_formatMoney(card.unitPriceCents)}')
                    .join('\n'),
          ),
          const SizedBox(height: 16),
          if (!_isMobileChrome)
            const _Notice(
              icon: Icons.phone_android_rounded,
              text:
                  'Importeren kan alleen in Chrome op een mobiele telefoon. Open deze QR-link op je telefoon en kies Chrome als browser.',
            ),
          if (_importError != null) ...<Widget>[
            const SizedBox(height: 12),
            _Notice(
              icon: Icons.error_outline_rounded,
              text: _importError!,
              isError: true,
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: !_isMobileChrome || _isImporting ? null : _import,
            icon: _isImporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.download_rounded),
            label: Text(_isImporting ? 'Importeren…' : 'Importeer evenement'),
            style: FilledButton.styleFrom(
              backgroundColor: _shareGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
            ),
          ),
          const SizedBox(height: 12),
          const _Notice(
            icon: Icons.info_outline_rounded,
            text:
                'De begunstigde, het evenement en de prijslijst worden gedeeld. Er wordt geen transactiegeschiedenis meegestuurd. Bestaande transacties op dit toestel blijven behouden.',
          ),
          const SizedBox(height: 8),
          const _Notice(
            icon: Icons.lock_outline_rounded,
            text:
                'De QR-link bevat de begunstigde en het volledige IBAN. Deel hem alleen met de bedoelde ontvangers.',
          ),
        ],
      ),
    );
  }

  Widget _buildSuccess(SharedEventImportResult result) {
    final String updateSummary = result.updatedPriceCards == 0
        ? '${result.addedPriceCards} prijskaart(en) toegevoegd'
        : '${result.addedPriceCards} toegevoegd, ${result.updatedPriceCards} bijgewerkt';

    return _Panel(
      icon: Icons.check_circle_outline_rounded,
      title: 'Evenement geïmporteerd',
      description:
          '${result.event.naam} is nu beschikbaar op deze telefoon.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _InfoBlock(
            title: 'Begunstigde',
            value: result.begunstigde.naam,
            secondary: result.begunstigde.iban,
          ),
          const SizedBox(height: 10),
          _InfoBlock(
            title: 'Prijslijst',
            value: updateSummary,
            secondary: 'Transactiegeschiedenis werd niet geïmporteerd.',
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: () => _openPriceList(result),
            icon: const Icon(Icons.receipt_long_rounded),
            label: const Text('Open prijslijst'),
            style: FilledButton.styleFrom(
              backgroundColor: _shareGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _goToBeneficiaries,
            child: const Text('Naar begunstigden'),
          ),
        ],
      ),
    );
  }

  String _formatMoney(int cents) {
    final int euros = cents ~/ 100;
    final int remainder = cents.abs() % 100;
    return '€$euros,${remainder.toString().padLeft(2, '0')}';
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.icon,
    required this.title,
    required this.description,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Icon(icon, size: 42, color: _shareGreen),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 22),
            child,
          ],
        ),
      ),
    );
  }
}

class _InfoBlock extends StatelessWidget {
  const _InfoBlock({
    required this.title,
    required this.value,
    this.secondary,
  });

  final String title;
  final String value;
  final String? secondary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F5F1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: const Color(0xFF64756D),
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (secondary != null && secondary!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              secondary!,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.text,
    this.isError = false,
  });

  final IconData icon;
  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isError ? const Color(0xFFFFF0EF) : const Color(0xFFF4F6F2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            icon,
            size: 18,
            color: isError ? const Color(0xFF9B3535) : _shareGreen,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: isError ? const Color(0xFF8F302C) : null,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
