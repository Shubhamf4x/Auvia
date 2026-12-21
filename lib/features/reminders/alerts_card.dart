import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../services/phone_link.dart';
import '../../widgets/common.dart';

class AlertsCard extends StatefulWidget {
  const AlertsCard({super.key});

  @override
  State<AlertsCard> createState() => _AlertsCardState();
}

class _AlertsCardState extends State<AlertsCard> with WidgetsBindingObserver {
  Alerts _alerts = (allowed: true, onTime: true);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final alerts = await PhoneLink.alerts();
    if (mounted) setState(() => _alerts = alerts);
  }

  Future<void> _allow() async {
    if (_alerts.allowed) return PhoneLink.allowOnTime();
    final status = await Permission.notification.request();
    if (!status.isGranted) await openAppSettings();
    await _check();
  }

  @override
  Widget build(BuildContext context) {
    if (_alerts.allowed && _alerts.onTime) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AppCard(
        child: Column(
          children: [
            Row(
              children: [
                IconDisc(
                  icon: Symbols.notifications_off_rounded,
                  color: AppColors.accentSoft,
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Text(
                    t(context, _alerts.allowed ? 'alertsLate' : 'alertsOff'),
                    style: AppText.bodyStrong,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            PrimaryButton(label: t(context, 'allowA'), onTap: _allow),
          ],
        ),
      ),
    );
  }
}
