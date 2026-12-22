import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/fmt.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/scope.dart';
import '../../services/sync/sync_service.dart';
import '../../services/sync/vault_api.dart';
import '../../services/sync/vault_crypto.dart';
import '../../widgets/common.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final _password = TextEditingController();
  bool _hidden = true;
  bool _busy = false;
  String? _problem;

  SyncService get _sync => AppScope.of(context).sync!;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync.loadInfo());
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    String? problem;
    try {
      await action();
    } on WrongPassword {
      problem = 'backupWrong';
    } on VaultException catch (error) {
      problem = error.reason.messageKey;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = problem;
    });
  }

  void _turnOn() {
    final password = _password.text;
    if (password.length < 8) {
      setState(() => _problem = 'errPassword');
      return;
    }
    _run(() async {
      await _sync.turnOn(password);
      _password.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final sync = _sync;
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final info = sync.info;
        final problem = _problem ?? (_busy ? null : sync.failure?.messageKey);
        return GlowScaffold(
          body: SafeArea(
            bottom: false,
            child: ListView(
              padding: EdgeInsets.fromLTRB(20, 8, 20, bottomInset(context)),
              children: [
                TopBar(title: t(context, 'backupT')),
                const SizedBox(height: 22),
                if (sync.isOn)
                  ..._on(context, sync)
                else if (info == null && sync.failure == null)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (info != null)
                  ..._off(context, found: info.key != null)
                else
                  PrimaryButton(
                    label: t(context, 'tryAgain'),
                    onTap: () => _run(sync.loadInfo),
                  ),
                if (problem != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    t(context, problem),
                    textAlign: TextAlign.center,
                    style: AppText.bodyStrong.copyWith(color: AppColors.danger),
                  ),
                  if (problem == VaultFailure.plan.messageKey) ...[
                    const SizedBox(height: 14),
                    PrimaryButton(
                      label: t(context, 'planSee'),
                      onTap: () => Navigator.pushNamed(context, '/plans'),
                    ),
                  ],
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _off(BuildContext context, {required bool found}) => [
    AppCard(
      child: Row(
        children: [
          IconDisc(
            icon: Symbols.cloud_upload_rounded,
            color: AppColors.accentSoft,
            size: 52,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              t(context, found ? 'backupFound' : 'backupMsg'),
              style: AppText.body,
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 16),
    TextField(
      controller: _password,
      obscureText: _hidden,
      enabled: !_busy,
      style: AppText.bodyStrong,
      autocorrect: false,
      enableSuggestions: false,
      onSubmitted: (_) => _turnOn(),
      decoration: InputDecoration(
        hintText: t(context, 'backupPassword'),
        suffixIcon: IconButton(
          onPressed: () => setState(() => _hidden = !_hidden),
          icon: Icon(
            _hidden
                ? Symbols.visibility_rounded
                : Symbols.visibility_off_rounded,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    ),
    const SizedBox(height: 10),
    Text(
      t(context, 'backupWarn'),
      style: AppText.caption,
      textAlign: TextAlign.center,
    ),
    const SizedBox(height: 18),
    PrimaryButton(
      label: t(
        context,
        _busy
            ? 'backupWorking'
            : found
            ? 'restoreA'
            : 'backupOn',
      ),
      icon: Symbols.lock_rounded,
      onTap: _busy ? null : _turnOn,
    ),
    if (found) ...[
      const SizedBox(height: 10),
      PrimaryButton(
        label: t(context, 'backupErase'),
        solid: false,
        onTap: _busy ? null : _confirmErase,
      ),
    ],
  ];

  List<Widget> _on(BuildContext context, SyncService sync) {
    final last = sync.lastBackup;
    final info = sync.info;
    return [
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconDisc(
                  icon: Symbols.cloud_done_rounded,
                  color: AppColors.accentSoft,
                  size: 52,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t(context, 'backupDone'), style: AppText.caption),
                      const SizedBox(height: 2),
                      Text(
                        sync.working
                            ? t(context, 'backupWorking')
                            : last == null
                            ? '–'
                            : Fmt.dateWithTime(last),
                        style: AppText.cardTitle,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (info != null) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: (info.used / info.limit).clamp(0, 1),
                  minHeight: 8,
                  color: AppColors.accentSoft,
                  backgroundColor: AppColors.accentSoft.withValues(alpha: 0.12),
                ),
              ),
              const SizedBox(height: 7),
              Text(
                '${(info.used / 1e6).toStringAsFixed(1)} / '
                '${(info.limit / 1e6).round()} MB',
                style: AppText.caption,
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 14),
      PrimaryButton(
        label: t(context, sync.working ? 'backupWorking' : 'backupNow'),
        icon: Symbols.sync_rounded,
        onTap: sync.working ? null : sync.sync,
      ),
      const SizedBox(height: 10),
      PrimaryButton(
        label: t(context, 'backupOff'),
        solid: false,
        onTap: () => _run(sync.turnOff),
      ),
      const SizedBox(height: 10),
      PrimaryButton(
        label: t(context, 'backupErase'),
        solid: false,
        onTap: _busy ? null : _confirmErase,
      ),
    ];
  }

  Future<void> _confirmErase() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(t(context, 'backupErase'), style: AppText.sectionHeading),
        content: Text(t(context, 'backupEraseMsg'), style: AppText.body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(t(context, 'cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(
              t(context, 'deleteA'),
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) await _run(_sync.erase);
  }
}
