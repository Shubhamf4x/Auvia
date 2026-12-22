import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'data/app_state.dart';
import 'services/account_photo.dart';
import 'services/ai/dahl_ai.dart';
import 'services/auth_service.dart';
import 'services/plans/plan_service.dart';
import 'services/sync/sync_service.dart';
import 'services/sync/vault_api.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kReleaseMode) debugPrint = (message, {wrapWidth}) {};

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
  final documents = await getApplicationDocumentsDirectory();
  final state = AppState(
    auth: auth,
    ai: auth == null ? null : DahlAi(auth.idToken),
    mediaFolder: Directory('${documents.path}/media'),
    fetchPhoto: fetchGooglePhoto,
  );
  if (auth != null) {
    state.sync = SyncService(state, VaultApi(auth.idToken));
    state.plans = PlanService(auth);
  }
  await state.loadTheme();
  runApp(AppRoot(state: state));
  await _removeOldModel();
  await _removeCopies();
}

Future<void> _removeCopies() async {
  const folders = {'scan', 'file_picker'};
  await for (final entry in (await getTemporaryDirectory()).list()) {
    final name = entry.uri.pathSegments.lastWhere((part) => part.isNotEmpty);
    if (folders.contains(name)) {
      await entry.delete(recursive: true);
    }
  }
}

Future<void> _removeOldModel() async {
  final files = await getApplicationSupportDirectory();
  final model = Directory('${files.parent.path}/no_backup/fea');
  if (model.existsSync()) await model.delete(recursive: true);
}
