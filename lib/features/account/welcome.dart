import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/scope.dart';
import '../../widgets/common.dart';
import 'auth_frame.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  static final _privacyPolicy = Uri.parse(
    'https://github.com/Shubhamf4x/Auvia#privacy',
  );

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.canPop(context);

    return AuthBackdrop(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Column(
                children: [
                  Expanded(
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(28, 14, 28, 36),
                        child: Column(
                          children: [
                            if (canPop) const TopBar(),
                            const Spacer(),
                            const SizedBox(height: 40),
                            const Wordmark(size: 26),
                            const SizedBox(height: 18),
                            Text(
                              t(context, 'welcomeTitle'),
                              textAlign: TextAlign.center,
                              style: AppText.display.copyWith(
                                color: Colors.white,
                                fontSize: 36,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              t(context, 'signInMsg'),
                              textAlign: TextAlign.center,
                              style: AppText.body.copyWith(
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  AuthSheet(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        24,
                        26,
                        24,
                        MediaQuery.paddingOf(context).bottom + 14,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PrimaryButton(
                            label: t(context, 'signIn'),
                            onTap: () =>
                                Navigator.pushNamed(context, '/log-in'),
                          ),
                          const SizedBox(height: 10),
                          PrimaryButton(
                            label: t(context, 'createAccount'),
                            solid: false,
                            onTap: () =>
                                Navigator.pushNamed(context, '/sign-up'),
                          ),
                          const SizedBox(height: 14),
                          if (!canPop)
                            TextButton(
                              onPressed: AppScope.of(context).skipSignIn,
                              child: Text(t(context, 'skipSignIn')),
                            ),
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
