import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'core/l10n.dart';
import 'core/theme.dart';
import 'data/app_state.dart';
import 'data/scope.dart';
import 'features/ai/ai_chat.dart';
import 'features/convert/convert.dart';
import 'features/home/recent.dart';
import 'features/library/item_detail.dart';
import 'features/library/library.dart';
import 'features/notes/notes.dart';
import 'features/reminders/reminder_new.dart';
import 'features/reminders/reminders_page.dart';
import 'features/screenshots/scan.dart';
import 'features/screenshots/upload.dart';
import 'features/search/search.dart';
import 'features/shell/lock_screen.dart';
import 'features/shell/shell.dart';
import 'features/tasks/task_new.dart';
import 'features/tasks/tasks.dart';
import 'widgets/common.dart';

class AppRoot extends StatefulWidget {
  final AppState state;
  const AppRoot({super.key, required this.state});

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> with WidgetsBindingObserver {
  static const _appearance = MethodChannel('auvia/appearance');

  bool _ready = false;
  String? _theme;
  String? _language;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.state.addListener(_syncAppearance);
    _syncAppearance();
    _bootstrap();
  }

  @override
  void dispose() {
    widget.state.removeListener(_syncAppearance);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      final s = widget.state;
      if ((s.appLockEnabled || s.biometricsEnabled) && s.sessionUnlocked) {
        s.lockNow();
      }
    }
  }

  Future<void> _bootstrap() async {
    await widget.state.load();
    _syncAppearance();
    if (mounted) setState(() => _ready = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestNotificationPermissionOnce();
    });
  }

  Future<void> _requestNotificationPermissionOnce() async {
    if (widget.state.notifPermAsked) return;
    try {
      await Permission.notification.request();
    } catch (_) {}
    await widget.state.markNotifPermAsked();
  }

  void _syncAppearance() {
    final AppState(:themeKey, :langCode) = widget.state;
    if (themeKey == _theme && langCode == _language) return;
    final started = _theme != null;
    final themeChanged = themeKey != _theme;
    _theme = themeKey;
    _language = langCode;
    AppColors.apply(themeKey);
    AppText.applyLanguage(langCode);
    if (themeChanged) _applySystemUI();
    if (started && mounted) context.visitChildElements(_repaint);
  }

  void _repaint(Element element) {
    element.markNeedsBuild();
    element.visitChildren(_repaint);
  }

  void _applySystemUI() {
    unawaited(
      _appearance
          .invokeMethod<void>('setLight', AppColors.isLight)
          .catchError((_) {}, test: (e) => e is MissingPluginException),
    );
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: AppColors.isLight
            ? Brightness.dark
            : Brightness.light,
        systemNavigationBarColor: AppColors.bg,
        systemNavigationBarIconBrightness: AppColors.isLight
            ? Brightness.dark
            : Brightness.light,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: widget.state,
      child: AnimatedBuilder(
        animation: widget.state,
        builder: (context, _) {
          return MaterialApp(
            title: 'Auvia',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.current,
            themeAnimationDuration: Duration.zero,
            onUnknownRoute: (_) =>
                MaterialPageRoute(builder: (_) => const MainShell()),
            locale: Locale(widget.state.langCode),
            supportedLocales: supportedLocales,
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: !_ready
                ? _splash()
                : _LockedGate(
                    locked:
                        (widget.state.appLockEnabled ||
                            widget.state.biometricsEnabled) &&
                        !widget.state.sessionUnlocked,
                  ),
            routes: {
              '/shell': (_) => const MainShell(),
              '/ai': (_) => const AiChatScreen(),
              '/ai-focus': (ctx) {
                final arg = ModalRoute.of(ctx)?.settings.arguments;
                return AiFocusScreen(prompt: arg is String ? arg : '');
              },
              '/tasks-page': (_) => const TasksScreen(),
              '/library-page': (_) => const LibraryScreen(),
              '/notes-page': (_) => const NotesScreen(),
              '/note-new': (_) => const NoteEditScreen(),
              '/reminders-page': (_) => const RemindersPage(),
              '/reminder-new': (ctx) {
                final arg = ModalRoute.of(ctx)?.settings.arguments;
                return ReminderNewScreen(
                  prefilledTitle: arg is String ? arg : null,
                );
              },
              '/scan': (_) => const ScanScreen(),
              '/upload': (_) => const UploadScreen(),
              '/task-new': (_) => const TaskNewScreen(),
              '/search': (_) => const SearchScreen(),
              '/convert': (_) => const ConvertScreen(),
              '/recent': (_) => const RecentScreen(),
              '/document': (ctx) {
                final id = ModalRoute.of(ctx)?.settings.arguments as String;
                return DocumentDetailScreen(itemId: id);
              },
              '/note-edit': (ctx) {
                final id = ModalRoute.of(ctx)?.settings.arguments as String?;
                return NoteEditScreen(noteId: id);
              },
              '/category': (ctx) {
                final arg = ModalRoute.of(ctx)?.settings.arguments;
                return CategoryScreen(filter: arg);
              },
            },
          );
        },
      ),
    );
  }

  Widget _splash() {
    return const GlowScaffold(
      placement: GlowPlacement.top,
      body: Center(
        child: HeroOrb(icon: Symbols.auto_awesome_rounded, size: 104),
      ),
    );
  }
}

class AiFocusScreen extends StatelessWidget {
  final String prompt;
  const AiFocusScreen({super.key, required this.prompt});

  @override
  Widget build(BuildContext context) {
    return AiChatScreen(initialPrompt: prompt);
  }
}

class _LockedGate extends StatelessWidget {
  final bool locked;
  const _LockedGate({required this.locked});

  @override
  Widget build(BuildContext context) {
    return locked ? LockScreen() : MainShell();
  }
}
