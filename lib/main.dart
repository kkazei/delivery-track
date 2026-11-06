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

  // Any error during startup shows a readable error screen instead of
  // leaving the app stuck on the launch screen.
  final AppScope scope;
  try {
    scope = await _startServices();
  } catch (error, stack) {
    runApp(StartupErrorApp(error: error, stack: stack));
    return;
  }
  runApp(scope);

  // Background work starts only after the first frame is on screen, so it can
  // never delay or break launching the app.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    // Catch up on today's dated backup in case the background job was delayed.
    unawaited(scope.backup.ensureDailyBackup());
    unawaited(_scheduleDailyBackup());
  });
}

Future<AppScope> _startServices() async {
  final prefs = await SharedPreferences.getInstance()
      .timeout(const Duration(seconds: 15));
  final repository = DeliveryRepository(DatabaseHelper.instance);
  final backup = BackupService(repository, prefs);
  final theme = ThemeService(prefs);
  // Wallpaper colors are optional; never let them block startup.
  await theme
      .loadWallpaperColor()
      .timeout(const Duration(seconds: 3), onTimeout: () {});
  repository.afterChange = backup.onDataChanged;

  return AppScope(
    repository: repository,
    backup: backup,
    theme: theme,
    export: ExportService(),
    child: const DeliveryTrackApp(),
  );
}

/// Shown only if the app fails to start, so the problem can be reported.
class StartupErrorApp extends StatelessWidget {
  const StartupErrorApp({super.key, required this.error, required this.stack});

  final Object error;
  final StackTrace stack;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DeliveryTrack',
      debugShowCheckedModeBanner: false,
      theme: ThemeService.build(Brightness.light),
      darkTheme: ThemeService.build(Brightness.dark),
      home: Scaffold(
        appBar: AppBar(title: const Text('DeliveryTrack could not start')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Your saved deliveries are safe. Please take a screenshot of '
                'this screen and send it to the developer.',
              ),
              const SizedBox(height: 16),
              SelectableText('$error\n\n$stack',
                  style:
                      const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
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
