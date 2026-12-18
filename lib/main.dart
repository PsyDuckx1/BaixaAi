import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'models/app_settings.dart';
import 'screens/home_screen.dart';
import 'screens/splash_screen.dart';
import 'services/downloader_service.dart';
import 'services/storage_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final storage = StorageService();
  final initialSettings = await storage.loadSettings();
  runApp(
    BaixaAiApp(
      storageService: storage,
      initialThemeMode: initialSettings.themeMode,
    ),
  );
}

class BaixaAiApp extends StatefulWidget {
  const BaixaAiApp({
    super.key,
    this.storageService,
    this.downloaderService,
    this.initialThemeMode,
    this.splashDuration = const Duration(milliseconds: 750),
    this.enableSplash = true,
  });

  final StorageService? storageService;
  final DownloaderClient? downloaderService;
  final AppThemeMode? initialThemeMode;
  final Duration splashDuration;
  final bool enableSplash;

  @override
  State<BaixaAiApp> createState() => _BaixaAiAppState();
}

class _BaixaAiAppState extends State<BaixaAiApp> {
  late final StorageService _storage;
  late AppThemeMode _themeMode;
  late bool _showSplash;

  @override
  void initState() {
    super.initState();
    _storage = widget.storageService ?? StorageService();
    _themeMode = widget.initialThemeMode ?? AppThemeMode.light;
    _showSplash = widget.enableSplash;
    if (widget.initialThemeMode == null) {
      _loadThemeMode();
    }
  }

  Future<void> _loadThemeMode() async {
    final settings = await _storage.loadSettings();
    if (!mounted) return;
    if (_themeMode != settings.themeMode) {
      setState(() {
        _themeMode = settings.themeMode;
      });
    }
  }

  void _handleSettingsChanged(AppSettings settings) {
    if (_themeMode != settings.themeMode) {
      setState(() {
        _themeMode = settings.themeMode;
      });
    }
  }

  void _handleSplashFinished() {
    if (!mounted || !_showSplash) return;
    setState(() {
      _showSplash = false;
    });
  }

  ThemeMode _toFlutterThemeMode(AppThemeMode mode) {
    switch (mode) {
      case AppThemeMode.light:
        return ThemeMode.light;
      case AppThemeMode.dark:
        return ThemeMode.dark;
      case AppThemeMode.system:
        return ThemeMode.system;
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BaixaAi',
      debugShowCheckedModeBanner: false,
      themeMode: _toFlutterThemeMode(_themeMode),
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      builder: (context, child) {
        final overlayStyle = AppTheme.systemUiOverlayStyleFor(
          Theme.of(context).brightness,
        );
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        child: _showSplash
            ? SplashScreen(
                key: const ValueKey('splash'),
                duration: widget.splashDuration,
                onFinished: _handleSplashFinished,
              )
            : HomeScreen(
                key: const ValueKey('home'),
                storageService: _storage,
                downloaderService: widget.downloaderService,
                onSettingsChanged: _handleSettingsChanged,
              ),
      ),
    );
  }
}
