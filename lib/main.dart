import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'data/app_state.dart';
import 'services/ai/phone_ai.dart';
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

  final phoneAi = LocalModelAi();
  final state = AppState(
    auth: await FirebaseAuthService.start(),
    phoneAi: phoneAi,
  );
  await state.loadTheme();
  runApp(AppRoot(state: state));
  await phoneAi.start();
}
