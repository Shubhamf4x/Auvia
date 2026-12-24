import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/orb.dart';
import 'auth_frame.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  static final _privacyPolicy = Uri.parse(
    'https://shubhamf4x.github.io/Auvia/privacy.html',
  );

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.canPop(context);

    return GlowScaffold(
      placement: GlowPlacement.top,
      body: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 14, 24, 10),
                  child: Column(
                    children: [
                      if (canPop)
                        const TopBar()
                      else
                        const SizedBox(height: 20),
                      const Wordmark(),
                      const SizedBox(height: 26),
                      Text(
                        t(context, 'welcomeTitle'),
                        textAlign: TextAlign.center,
                        style: AppText.display.copyWith(fontSize: 34),
                      ),
                      const SizedBox(height: 28),
                      const Spacer(),
                      const Orb(size: 204, grounded: true),
                      const Spacer(),
                      const SizedBox(height: 20),
                      Text(
                        t(context, 'signInMsg'),
                        textAlign: TextAlign.center,
                        style: AppText.body.copyWith(fontSize: 15),
                      ),
                      const SizedBox(height: 26),
                      PrimaryButton(
                        label: t(context, 'signIn'),
                        onTap: () => Navigator.pushNamed(context, '/log-in'),
                      ),
                      const SizedBox(height: 10),
                      PrimaryButton(
                        label: t(context, 'createAccount'),
                        solid: false,
                        onTap: () => Navigator.pushNamed(context, '/sign-up'),
                      ),
                      const SizedBox(height: 14),
                      TextButton(
                        onPressed: () => launchUrl(
                          _privacyPolicy,
                          mode: LaunchMode.externalApplication,
                        ),
                        child: Text(
                          t(context, 'privacyPolicy'),
                          style: AppText.caption.copyWith(
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
