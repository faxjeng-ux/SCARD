import 'package:flutter/material.dart';
import 'screens/lock_screen.dart';
import 'screens/main_shell.dart';
import 'services/security_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SecurityService.instance.init();
  runApp(const SCardApp());
}

class SCardApp extends StatefulWidget {
  const SCardApp({super.key});

  @override
  State<SCardApp> createState() => _SCardAppState();
}

class _SCardAppState extends State<SCardApp> with WidgetsBindingObserver {
  final _security = SecurityService.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _security.addListener(_onSecurityChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _security.removeListener(_onSecurityChanged);
    super.dispose();
  }

  void _onSecurityChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _security.recordActivity();
    } else if (state == AppLifecycleState.resumed) {
      _security.checkIdleTimeout();
    }
  }

  ThemeData _buildTheme(String template) {
    if (template == SecurityService.templateDark) {
      return ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFF59E0B),
          primary: const Color(0xFFF59E0B),
          secondary: const Color(0xFF3186FF),
          surface: const Color(0xFF1E293B),
          brightness: Brightness.dark,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1E293B),
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
          isDense: true,
        ),
      );
    }

    if (template == SecurityService.templateMinimal) {
      return ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1A73E8),
          primary: const Color(0xFF1A73E8),
          secondary: const Color(0xFF0D2B4E),
          brightness: Brightness.light,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Color(0xFF0F172A),
          elevation: 0,
        ),
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
          isDense: true,
        ),
      );
    }

    // 預設：模板 A（SWICO 企業深海藍）
    return ThemeData(
      brightness: Brightness.light,
      scaffoldBackgroundColor: const Color(0xFFF4F7FB),
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF0D2B4E),
        primary: const Color(0xFF0D2B4E),
        secondary: const Color(0xFF1A73E8),
        tertiary: const Color(0xFFF59E0B),
        brightness: Brightness.light,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0D2B4E),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      useMaterial3: true,
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        isDense: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _security.recordActivity(),
      child: MaterialApp(
        title: 'S-CARD 崇瑋名片通',
        debugShowCheckedModeBanner: false,
        theme: _buildTheme(_security.themeTemplate),
        home: _security.isLocked ? const LockScreen() : const MainShell(),
      ),
    );
  }
}
