import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/store.dart';

import 'core/motion/three_d.dart';
import 'core/theme/app_theme.dart';
import 'features/accounts/accounts_screen.dart';
import 'features/analytics/analytics_screen.dart';
import 'features/assistant/assistant_screen.dart';
import 'features/budgets/budgets_screen.dart';
import 'features/onboarding/auth_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/onboarding/welcome_screen.dart';
import 'features/shell/home_shell.dart';
import 'features/simulator/simulator_screen.dart';
import 'features/splash/splash_screen.dart';

final appTheme = buildTheme();

/// Splash → welcome. On web previews, `?screen=` opens a screen directly for design review.
class RootFlow extends ConsumerWidget {
  const RootFlow({super.key});

  static Widget? _review(String? name) => switch (name) {
        'welcome' => const WelcomeScreen(),
        'auth' => const AuthScreen(signUp: true),
        'onboarding' => const OnboardingScreen(),
        'home' => HomeShell(initialTab: int.tryParse(Uri.base.queryParameters['tab'] ?? '') ?? 0),
        'simulator' => const SimulatorScreen(),
        'budgets' => const BudgetsScreen(),
        'accounts' => const AccountsScreen(),
        'forecast' => const AnalyticsScreen(forecast: true),
        'stats' => const AnalyticsScreen(),
        'assistant' => const AssistantScreen(),
        _ => null,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final review = _review(Uri.base.queryParameters['screen']);
    if (review != null) return review;
    return SplashScreen(
      onDone: () async {
        // A saved session goes straight to the dashboard (works offline too).
        await ref.read(storeProvider.notifier).ready;
        if (!context.mounted) return;
        final connected = ref.read(storeProvider).mode == AppMode.connected;
        Navigator.of(context).pushReplacement(DoorRoute(connected ? const HomeShell() : const WelcomeScreen()));
      },
    );
  }
}
