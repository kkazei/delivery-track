import 'package:flutter/widgets.dart';

import 'database/delivery_repository.dart';
import 'services/backup_service.dart';
import 'services/export_service.dart';
import 'services/theme_service.dart';

/// Makes the app's long-lived services available to every screen.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.repository,
    required this.backup,
    required this.theme,
    required this.export,
    required super.child,
  });

  final DeliveryRepository repository;
  final BackupService backup;
  final ThemeService theme;
  final ExportService export;

  static AppScope of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found in the widget tree.');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => false;
}
