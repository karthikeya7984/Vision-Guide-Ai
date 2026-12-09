import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'config/app_config.dart';
import 'core/app_services.dart';
import 'core/theme/app_theme.dart';
import 'providers/assistant_provider.dart';
import 'providers/connectivity_provider.dart';
import 'providers/navigation_provider.dart';
import 'providers/ocr_provider.dart';
import 'providers/runtime_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/vision_provider.dart';
import 'providers/voice_provider.dart';
import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/splash_screen.dart';
import 'services/runtime/adaptive_runtime.dart';

class VisionGuideApp extends StatelessWidget {
  const VisionGuideApp({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    final adaptiveRuntime = AdaptiveRuntime(modelManager: services.modelManager);

    return MultiProvider(
      providers: [
        Provider<AppServices>.value(value: services),
        ChangeNotifierProvider(
          create: (_) => SettingsProvider(services, runtime: adaptiveRuntime)..load(),
        ),
        ChangeNotifierProvider(
          create: (_) => RuntimeProvider(services, runtime: adaptiveRuntime),
        ),
        ChangeNotifierProvider(
          create: (_) => ConnectivityProvider()..initialize(),
        ),
        ChangeNotifierProvider(create: (_) => VisionProvider(services)),
        ChangeNotifierProvider(create: (_) => AssistantProvider(services)),
        ChangeNotifierProvider(create: (_) => OcrProvider(services)),
        ChangeNotifierProvider(create: (_) => NavigationProvider(services)),
        ChangeNotifierProvider(create: (_) => VoiceProvider(services)),
      ],
      child: const _AppRoot(),
    );
  }
}

class _AppRoot extends StatelessWidget {
  const _AppRoot();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final textScale = settings.textScale;

    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(textScale: textScale),
      darkTheme: AppTheme.dark(textScale: textScale),
      themeMode: settings.themeMode,
      home: Builder(
        builder: (context) {
          if (settings.isLoading) return const SplashScreen();
          if (!settings.onboarded) return const OnboardingScreen();
          return const HomeScreen();
        },
      ),
    );
  }
}
