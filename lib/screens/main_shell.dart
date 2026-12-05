import 'package:flutter/material.dart';
import '../services/backup_service.dart';
import '../services/update_service.dart';
import 'home_screen.dart';
import 'my_qr_screen.dart';
import 'scan_tab_screen.dart';
import 'settings_screen.dart';
import 'team_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;
  int _reloadToken = 0;

  @override
  void initState() {
    super.initState();
    _startupTasks();
  }

  Future<void> _startupTasks() async {
    final backup = await BackupService.runPeriodicBackupIfDue();
    if (backup != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已完成本週期自動本機備份')),
      );
    }
    if (mounted) {
      await UpdateService.checkForUpdate(context, silentIfLatest: true);
    }
  }

  void _refreshAll() {
    setState(() => _reloadToken++);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        key: ValueKey('home_$_reloadToken'),
        onSwitchToScan: () => setState(() => _currentIndex = 1),
      ),
      ScanTabScreen(
        onCardsUpdated: () {
          _refreshAll();
          setState(() => _currentIndex = 0);
        },
      ),
      const MyQrScreen(),
      TeamScreen(key: ValueKey('team_$_reloadToken')),
      SettingsScreen(onProfileSaved: _refreshAll),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (idx) {
          setState(() => _currentIndex = idx);
          if (idx == 0 || idx == 3) _refreshAll();
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.contact_page_outlined),
            selectedIcon: Icon(Icons.contact_page),
            label: '名片庫',
          ),
          NavigationDestination(
            icon: Icon(Icons.qr_code_scanner_outlined),
            selectedIcon: Icon(Icons.qr_code_scanner),
            label: '掃描',
          ),
          NavigationDestination(
            icon: Icon(Icons.badge_outlined),
            selectedIcon: Icon(Icons.badge),
            label: '我的名片',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups),
            label: '團隊',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: '設定',
          ),
        ],
      ),
    );
  }
}
