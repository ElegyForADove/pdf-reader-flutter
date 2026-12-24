import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/data/importer.dart';
import 'core/data/models.dart';
import 'core/data/repository.dart';
import 'core/theme/m3_colors.dart';
import 'core/theme/m3_theme.dart';
import 'core/theme/m3_tokens.dart';
import 'features/library/library_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(const PdfReaderApp());
}

class PdfReaderApp extends StatefulWidget {
  const PdfReaderApp({super.key});

  @override
  State<PdfReaderApp> createState() => _PdfReaderAppState();
}

class _PdfReaderAppState extends State<PdfReaderApp>
    with WidgetsBindingObserver {
  final AppRepository _repo = AppRepository();
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _repo.load().then((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _repo.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 切后台立即释放屏幕常亮（低耗电的关键之一）
    if (state == AppLifecycleState.resumed) {
      _applyKeepScreenOn(true);
    } else {
      _applyKeepScreenOn(false);
    }
  }

  void _applyKeepScreenOn(bool on) {
    SystemChrome.setEnabledSystemUIMode(
      on ? SystemUiMode.edgeToEdge : SystemUiMode.edgeToEdge,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _repo,
      builder: (context, _) {
        final brightness = _resolveBrightness(_repo.themeMode);
        final theme = buildM3Theme(brightness: brightness);
        return MaterialApp(
          title: 'PDF 阅读器',
          debugShowCheckedModeBanner: false,
          theme: theme,
          darkTheme: buildM3Theme(brightness: Brightness.dark),
          themeMode: _themeMode(_repo.themeMode),
          home: _ready
              ? LibraryScreen(repo: _repo)
              : _SplashScreen(brightness: brightness),
        );
      },
    );
  }

  Brightness _resolveBrightness(AppThemeMode mode) {
    switch (mode) {
      case AppThemeMode.light:
        return Brightness.light;
      case AppThemeMode.dark:
      case AppThemeMode.black:
        return Brightness.dark;
      case AppThemeMode.sepia:
        return Brightness.light;
      case AppThemeMode.system:
        return MediaQuery.platformBrightnessOf(context);
    }
  }

  ThemeMode _themeMode(AppThemeMode mode) {
    switch (mode) {
      case AppThemeMode.light:
      case AppThemeMode.sepia:
        return ThemeMode.light;
      case AppThemeMode.dark:
      case AppThemeMode.black:
        return ThemeMode.dark;
      case AppThemeMode.system:
        return ThemeMode.system;
    }
  }
}

/// 启动占位 —— 加载本地数据期间的短暂画面
class _SplashScreen extends StatelessWidget {
  const _SplashScreen({required this.brightness});

  final Brightness brightness;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(M3Shape.extraLarge),
              ),
              child: Icon(Icons.picture_as_pdf_rounded,
                  size: 36, color: scheme.onPrimaryContainer),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: 120,
              child: LinearProgressIndicator(
                minHeight: 3,
                backgroundColor: scheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation(scheme.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
