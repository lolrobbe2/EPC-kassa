import 'package:flutter/material.dart';

import 'app.dart';
import 'repositories/app_repositories.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load every repository before rendering the application.
  final AppRepositories repositories = await AppRepositories.create();

  runApp(EpcQrCodeApp(repositories: repositories));
}
