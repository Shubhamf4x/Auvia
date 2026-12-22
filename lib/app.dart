import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'core/l10n.dart';
import 'core/theme.dart';
import 'data/app_state.dart';
import 'data/scope.dart';
import 'features/account/confirm_email.dart';
import 'features/account/sign_in.dart';
import 'features/account/welcome.dart';
import 'features/ai/ai_chat.dart';
import 'features/convert/convert.dart';
import 'features/home/recent.dart';
import 'features/library/item_detail.dart';
import 'features/library/library.dart';
import 'features/notes/notes.dart';
import 'features/plans/plans.dart';
import 'features/profile/backup.dart';
import 'features/reminders/reminder_new.dart';
import 'features/reminders/reminders_page.dart';
import 'features/screenshots/add_document.dart';
import 'features/search/search.dart';
import 'features/shell/shell.dart';
import 'features/spending/spending.dart';
import 'features/tasks/task_new.dart';
import 'features/tasks/tasks.dart';
import 'services/phone_link.dart';
import 'services/plans/plan.dart';
import 'widgets/brand_star.dart';
import 'widgets/common.dart';

class AppRoot extends StatefulWidget {
  final AppState state;
  const AppRoot({super.key, required this.state});

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> with WidgetsBindingObserver {
  static const _openable = {
    '/scan',
    '/task-new',
    '/tasks-page',
    '/reminders-page',
  };
  static const _appearance = MethodChannel('auvia/appearance');

  final _navigator = GlobalKey<NavigatorState>();
  late final _watch = _HomeWatch(_welcomeToPlans);
  bool _ready = false;
  String? _theme;
  String? _language;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.state.addListener(_onChange);
    widget.state.plans?.addListener(_welcomeToPlans);
    _syncAppearance();
    _bootstrap();
  }

  @override
  void dispose() {
    widget.state.removeListener(_onChange);
    widget.state.sync?.dispose();
    widget.state.plans?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.state.auth?.refresh());
      if (_ready) unawaited(widget.state.plans?.refresh());
      if (_ready) unawaited(widget.state.sync?.sync());
    }
  }

  Future<void> _bootstrap() async {
    await widget.state.load();
    _syncAppearance();
    if (!mounted) return;
    setState(() => _ready = true);
    _tellPhone();
    unawaited(widget.state.sync?.start());
    unawaited(widget.state.plans?.start());
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final route = await PhoneLink.firstRoute(_open);
      if (route != null) _open(route);
      await _requestNotificationPermissionOnce();
    });
  }

  void _open(String route) {
    if (!widget.state.isOpen || !_openable.contains(route)) return;
    _navigator.currentState?.pushNamed(route);
  }

  void _onChange() {
    _syncAppearance();
    if (_ready) _tellPhone();
    _welcomeToPlans();
  }

  Plan? get _planToShow {
    if (!_ready || !widget.state.isOpen) return null;
    final plan = widget.state.plans?.status?.plan;
    return plan == Plan.trial || plan == Plan.none ? plan : null;
  }

  void _welcomeToPlans() {
    if (_planToShow == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final navigator = _navigator.currentState;
      final plan = _planToShow;
      if (!mounted || plan == null || navigator == null) return;
      if (navigator.canPop()) return;
      if (!await widget.state.firstLookAtPlans(plan) || !mounted) return;
      unawaited(navigator.pushNamed('/plans', arguments: true));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _tellPhone() {
    final AppState(:isOpen, :needsSignIn) = widget.state;
    if (isOpen || needsSignIn) unawaited(PhoneLink.update(widget.state));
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
    if (themeChanged) _tellAndroid();
    if (started && mounted) context.visitChildElements(_repaint);
  }

  void _repaint(Element element) {
    element.markNeedsBuild();
    element.visitChildren(_repaint);
  }

  void _tellAndroid() {
    unawaited(
      _appearance
          .invokeMethod<void>('setLight', AppColors.isLight)
          .catchError((_) {}, test: (e) => e is MissingPluginException),
    );
  }

  SystemUiOverlayStyle get _systemBars {
    final icons = AppColors.isLight ? Brightness.dark : Brightness.light;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: icons,
      systemNavigationBarColor: AppColors.bg,
      systemNavigationBarIconBrightness: icons,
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
            navigatorKey: _navigator,
            navigatorObservers: [_watch],
            debugShowCheckedModeBanner: false,
            theme: AppTheme.current,
            themeAnimationDuration: Duration.zero,
            builder: (_, child) => AnnotatedRegion<SystemUiOverlayStyle>(
              value: _systemBars,
              child: child!,
            ),
            onUnknownRoute: (_) =>
                MaterialPageRoute(builder: (_) => const MainShell()),
            locale: Locale(widget.state.langCode),
            supportedLocales: supportedLocales,
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: _ready && widget.state.needsSignIn
                ? const WelcomeScreen()
                : _ready && widget.state.isOpen
                ? const MainShell()
                : _splash(),
            routes: {
              '/shell': (_) => const MainShell(),
              '/sign-in': (_) => const WelcomeScreen(),
              '/log-in': (_) => const LogInScreen(),
              '/sign-up': (_) => const SignUpScreen(),
              '/confirm-email': (_) => const ConfirmEmailScreen(),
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
              '/scan': (_) => const AddDocumentScreen(scan: true),
              '/upload': (ctx) {
                final arg = ModalRoute.of(ctx)?.settings.arguments;
                return AddDocumentScreen(
                  scan: false,
                  target: arg is AddTarget ? arg : null,
                );
              },
              '/spending': (_) => const SpendingScreen(),
              '/plans': (_) => const PlansScreen(),
              '/backup': (_) => const BackupScreen(),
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
    return GlowScaffold(
      placement: GlowPlacement.top,
      body: Center(
        child: !widget.state.openFailed
            ? const BrandStar(size: 112)
            : Builder(
                builder: (context) => Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        t(context, 'errAuth'),
                        style: AppText.cardTitle,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      PrimaryButton(
                        label: t(context, 'tryAgain'),
                        onTap: () => unawaited(widget.state.openSpace()),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _HomeWatch extends NavigatorObserver {
  final VoidCallback onHome;
  _HomeWatch(this.onHome);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute?.isFirst ?? false) onHome();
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
