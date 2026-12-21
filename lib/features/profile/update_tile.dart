import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../services/update_service.dart';
import '../../widgets/common.dart';

class UpdateTile extends StatefulWidget {
  final Future<UpdateCheckResult> Function() check;
  const UpdateTile({super.key, this.check = UpdateService.checkForUpdate});

  @override
  State<UpdateTile> createState() => _UpdateTileState();
}

class _UpdateTileState extends State<UpdateTile> {
  bool _checking = false;

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);
    final result = await widget.check();
    if (!mounted) return;
    setState(() => _checking = false);

    switch (result) {
      case UpdateAvailable():
        await _showUpdate(result);
      case UpdateUpToDate():
        _snack('${t(context, 'upToDate')} (v${result.currentVersion})');
      case UpdateCheckError():
        _snack(
          t(context, switch (result.failure) {
            UpdateFailure.network => 'updateNoNetwork',
            UpdateFailure.rateLimited => 'updateRateLimit',
            UpdateFailure.unreadable => 'updateFailed',
          }),
        );
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showUpdate(UpdateAvailable update) async {
    final notes = update.releaseNotes.trim();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        icon: Icon(
          Symbols.system_update_rounded,
          color: AppColors.accentSoft,
          size: 30,
        ),
        title: Text(
          t(context, 'updateAvailable'),
          style: AppText.sectionHeading,
          textAlign: TextAlign.center,
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'v${update.currentVersion}  →  v${update.latestVersion}',
                textDirection: TextDirection.ltr,
                style: AppText.bodyStrong.copyWith(color: AppColors.accentSoft),
              ),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 14),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 200),
                  child: SingleChildScrollView(
                    child: Text(notes, style: AppText.body),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(
              t(context, 'updateLater'),
              style: AppText.bodyStrong.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialog, true),
            icon: const Icon(Symbols.download_rounded, size: 18),
            label: Text(
              t(context, update.isApk ? 'downloadUpdate' : 'viewRelease'),
            ),
          ),
        ],
      ),
    );
    if (accepted != true) return;

    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(update.downloadUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
    if (!opened && mounted) _snack(t(context, 'updateFailed'));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassRow(
        disc: true,
        icon: Symbols.system_update_rounded,
        label: t(context, 'checkUpdates'),
        onTap: _check,
        trailing: _checking
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                Symbols.chevron_right_rounded,
                color: AppColors.textSecondary,
              ),
      ),
    );
  }
}

class AppVersionLabel extends StatefulWidget {
  const AppVersionLabel({super.key});

  @override
  State<AppVersionLabel> createState() => _AppVersionLabelState();
}

class _AppVersionLabelState extends State<AppVersionLabel> {
  final _info = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: _info,
      builder: (_, snapshot) => Text(
        snapshot.hasData ? 'Auvia · v${snapshot.data!.version}' : 'Auvia',
        style: AppText.caption.copyWith(color: AppColors.textFaint),
      ),
    );
  }
}
