import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'services/app_controller.dart';
import 'services/platform_bridge.dart';
import 'ui/screens/onboarding_screen.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';
import 'ui/widgets/common.dart';

class SalatTrackerApp extends StatelessWidget {
  const SalatTrackerApp({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      controller: controller,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final s = controller.settings;
          return MaterialApp(
            title: 'Salat Tracker',
            debugShowCheckedModeBanner: false,
            themeMode: s.themeMode,
            theme: AppTheme.build(s, Brightness.light),
            darkTheme: AppTheme.build(s, Brightness.dark),
            builder: (context, child) {
              // User text size on top of the system font scale, kept within a
              // range the layouts are designed for.
              final mq = MediaQuery.of(context);
              final scale = (mq.textScaler.scale(1) * s.textScale).clamp(0.8, 1.6).toDouble();
              return MediaQuery(
                data: mq.copyWith(textScaler: TextScaler.linear(scale)),
                child: _SystemChrome(child: child!),
              );
            },
            home: s.onboarded && controller.hasLocation ? const AppShell() : const OnboardingScreen(),
          );
        },
      ),
    );
  }
}

/// Keeps status/navigation bars (Android) and the title bar (Windows) in
/// sync with the current theme.
class _SystemChrome extends StatelessWidget {
  const _SystemChrome({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    if (Platform.isWindows) {
      WindowsBridge.setTitleBar(theme.colorScheme.surface.toARGB32(), dark);
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
      child: child,
    );
  }
}
