import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'app_scope.dart';
import 'database/database_helper.dart';
import 'database/delivery_repository.dart';
import 'screens/add_delivery_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/history_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/settings_screen.dart';
import 'services/backup_service.dart';
import 'services/export_service.dart';
import 'services/theme_service.dart';
import 'widgets/bottom_navigation.dart';
import 'widgets/fade_through_stack.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final repository = DeliveryRepository(DatabaseHelper.instance);
  final backup = BackupService(repository, prefs);
  final theme = ThemeService(prefs);
  await theme.loadWallpaperColor();
  repository.afterChange = backup.onDataChanged;

  runApp(AppScope(
    repository: repository,
    backup: backup,
    theme: theme,
    export: ExportService(),
    child: const DeliveryTrackApp(),
  ));

  // Catch up on today's dated backup in case the background job was delayed.
  unawaited(backup.ensureDailyBackup());
  unawaited(_scheduleDailyBackup());
}

Future<void> _scheduleDailyBackup() async {
  try {
    await Workmanager().initialize(backupCallbackDispatcher);
    await Workmanager().registerPeriodicTask(
      dailyBackupTask,
      dailyBackupTask,
      frequency: const Duration(hours: 24),
    );
  } catch (e) {
    debugPrint('Could not schedule daily backup: $e');
  }
}

class DeliveryTrackApp extends StatelessWidget {
  const DeliveryTrackApp({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    return ListenableBuilder(
      listenable: Listenable.merge([theme.mode, theme.useDynamicColor]),
      builder: (context, _) {
        final seed = theme.useDynamicColor.value ? theme.wallpaperColor : null;
        return MaterialApp(
          title: 'DeliveryTrack',
          debugShowCheckedModeBanner: false,
          theme: ThemeService.build(Brightness.light, wallpaperColor: seed),
          darkTheme: ThemeService.build(Brightness.dark, wallpaperColor: seed),
          themeMode: theme.mode.value,
          home: const HomeShell(),
        );
      },
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _pages = <Widget>[
    DashboardScreen(),
    HistoryScreen(),
    ReportsScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FadeThroughStack(index: _index, children: _pages),
      floatingActionButton: _index <= 1
          ? FloatingActionButton.extended(
              onPressed: () => openDeliveryEditor(context),
              icon: const Icon(Icons.add),
              label: const Text('Add delivery'),
            )
          : null,
      bottomNavigationBar: AppBottomNavigation(
        selectedIndex: _index,
        onSelected: (i) => setState(() => _index = i),
      ),
    );
  }
}
