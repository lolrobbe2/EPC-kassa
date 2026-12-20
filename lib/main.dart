import 'package:flutter/material.dart';

import 'app.dart';
import 'repositories/app_repositories.dart';
import 'utils/shared_event_bundle.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load every repository before rendering the application.
  final AppRepositories repositories = await AppRepositories.create();

  // Flutter's default web URL strategy uses the fragment for navigation.
  // Shared data is stored after the fragment's '?' so it never reaches the
  // GitHub Pages server in the HTTP request.
  final String shareFragment = Uri.base.fragment;
  String? shareToken;
  bool sellerMode = false;
  String? tokenParseError;
  try {
    final int fragmentQueryIndex = shareFragment.indexOf('?');
    final String fragmentParameters = fragmentQueryIndex >= 0
        ? shareFragment.substring(fragmentQueryIndex + 1)
        : shareFragment;
    final Map<String, String> parameters =
        Uri.splitQueryString(fragmentParameters);
    if (parameters.containsKey('sell')) {
      shareToken = parameters['sell'];
      sellerMode = true;
    } else {
      shareToken = parameters['share'];
    }
  } on FormatException catch (_) {
    tokenParseError = 'De link bevat ongeldige parameters.';
  }

  SharedEventBundle? sharedBundle;
  String? sharedImportError = tokenParseError;

  if (shareToken != null) {
    try {
      sharedBundle = SharedEventBundle.fromToken(shareToken);
    } on FormatException catch (error) {
      sharedImportError = error.message;
    }
  }

  runApp(
    EpcQrCodeApp(
      repositories: repositories,
      sharedBundle: sharedBundle,
      sharedImportError: sharedImportError,
      sellerMode: sellerMode,
    ),
  );
}
