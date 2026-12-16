import 'package:flutter/material.dart';
import 'screens/card_fullscreen_viewer.dart';
import 'screens/lock_screen.dart';
import 'screens/main_shell.dart';
import 'services/motion_shortcut_service.dart';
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
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  bool _isQuickQrOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _security.addListener(_onSecurityChanged);
    _security.initPlatformSecurityChannel(_handleIosScreenshot);
    MotionShortcutService.instance.configure(
      onShakeTriggered: _handleShakeShortcut,
      onFlipLockTriggered: _handleFlipLock,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _security.removeListener(_onSecurityChanged);
    MotionShortcutService.instance.dispose();
    super.dispose();
  }

  void _onSecurityChanged() {
    MotionShortcutService.instance.syncState();
    if (mounted) setState(() {});
  }

  void _handleIosScreenshot() {
    final ctx = _navigatorKey.currentContext;
    if (ctx == null) return;
    showDialog(
      context: ctx,
      builder: (dlgCtx) => AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: Color(0xFFDC2626),
          size: 40,
        ),
        title: const Text('資安警示：偵測到螢幕截圖'),
        content: Text(
          '崇瑋企業名片資料受 NDA 保密規範保護，嚴禁私自截圖外流。\n\n'
          '本次操作人員（${_security.employeeEmail.isNotEmpty ? _security.employeeEmail : _security.employeeName}）與時間已寫入稽核紀錄。',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dlgCtx),
            child: const Text('我已了解'),
          ),
        ],
      ),
    );
  }

  void _handleShakeShortcut() {
    if (_security.isLocked) return;
    final nav = _navigatorKey.currentState;
    if (nav == null) return;
    if (_isQuickQrOpen) {
      if (nav.canPop()) nav.pop();
      return;
    }
    _isQuickQrOpen = true;
    nav
        .push(MaterialPageRoute(builder: (_) => const QuickMyCardScreen()))
        .whenComplete(() {
      _isQuickQrOpen = false;
    });
  }

  void _handleFlipLock() {
    if (_isQuickQrOpen) {
      final nav = _navigatorKey.currentState;
      if (nav != null && nav.canPop()) nav.pop();
      _isQuickQrOpen = false;
    }
    _security.lockNow(force: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _security.recordActivity();
      MotionShortcutService.instance.setAppResumed(false);
    } else if (state == AppLifecycleState.resumed) {
      _security.checkTimeIntegrity();
      _security.checkIdleTimeout();
      MotionShortcutService.instance.setAppResumed(true);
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
        navigatorKey: _navigatorKey,
        title: 'S-CARD 崇瑋名片通',
        debugShowCheckedModeBanner: false,
        theme: _buildTheme(_security.themeTemplate),
        home: _security.isLocked ? const LockScreen() : const MainShell(),
      ),
    );
  }
}
