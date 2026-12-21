import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'data/app_state.dart';
import 'services/ai/dahl_ai.dart';
import 'services/auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    if (kDebugMode) {
      debugPrint('Auvia error: ${details.exception}');
    }
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    if (kDebugMode) {
      debugPrint('Auvia uncaught: $error');
    }
    return true;
  };

  final auth = await FirebaseAuthService.start();
  final state = AppState(
    auth: auth,
    ai: auth == null ? null : DahlAi(auth.idToken),
  );
  await state.loadTheme();
  runApp(AppRoot(state: state));
  await _removeOldModel();
}

Future<void> _removeOldModel() async {
  final files = await getApplicationSupportDirectory();
  final model = Directory('${files.parent.path}/no_backup/fea');
  if (model.existsSync()) await model.delete(recursive: true);
}
