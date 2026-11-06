import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../services/backup_service.dart';
import '../utils/currency_formatter.dart';
import '../utils/date_formatter.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final AppScope _scope;
  DateTime? _lastBackup;
  int _recordCount = 0;
  bool _busy = false;

  BackupService get _backup => _scope.backup;

  @override
  void initState() {
    super.initState();
    _scope = AppScope.of(context);
    _backup.changes.addListener(_refresh);
    _scope.repository.revision.addListener(_refresh);
    _refresh();
  }

  @override
  void dispose() {
    _backup.changes.removeListener(_refresh);
    _scope.repository.revision.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final last = await _backup.lastBackupTime();
      final count = await _scope.repository.count();
      if (!mounted) return;
      setState(() {
        _lastBackup = last;
        _recordCount = count;
      });
    } catch (_) {
      // Leave the previous values in place.
    }
  }

  void _snack(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _guarded(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) _snack('Something went wrong: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _backupNow() => _guarded(() async {
        final file = await _backup.createManualBackup();
        if (mounted) _snack('Backup saved: ${file.uri.pathSegments.last}');
      });

  Future<void> _chooseFolder() => _guarded(() async {
        final path = await FilePicker.platform
            .getDirectoryPath(dialogTitle: 'Choose a backup folder');
        if (path == null) return;
        final error = await _backup.setMirrorDirectory(path);
        if (!mounted) return;
        _snack(error ?? 'Backups will also be copied to $path');
      });

  Future<void> _clearFolder() => _guarded(() async {
        await _backup.setMirrorDirectory(null);
        if (mounted) _snack('Stopped copying backups to the folder');
      });

  Future<void> _shareBackup() => _guarded(() async {
        final file = await _backup.createManualBackup();
        await _scope.export.shareFile(file, subject: 'DeliveryTrack backup');
      });

  Future<void> _restoreFromList() async {
    final backups = await _backup.listBackups();
    if (!mounted) return;
    if (backups.isEmpty) {
      _snack('No backups found on this device.');
      return;
    }
    final file = await showModalBottomSheet<File>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetContext).size.height * 0.7),
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(title: Text('Choose a backup to restore')),
              for (final b in backups)
                ListTile(
                  leading: const Icon(Icons.restore),
                  title: Text(b.kind.label),
                  subtitle:
                      Text('${DateFormatter.dateTime(b.modified)}\n${b.name}'),
                  isThreeLine: true,
                  onTap: () => Navigator.of(sheetContext).pop(b.file),
                ),
            ],
          ),
        ),
      ),
    );
    if (file != null) await _restore(file);
  }

  Future<void> _restoreFromFile() async {
    final FilePickerResult? result;
    try {
      result = await FilePicker.platform.pickFiles(
        dialogTitle: 'Choose a DeliveryTrack backup (.json)',
        type: FileType.any,
      );
    } catch (e) {
      if (mounted) _snack('Could not open the file picker: $e');
      return;
    }
    final path = result?.files.single.path;
    if (path == null) return;
    await _restore(File(path));
  }

  Future<void> _restore(File file) async {
    final BackupData data;
    try {
      data = await _backup.readBackup(file);
    } on BackupFormatException catch (e) {
      if (mounted) await _showMessage('Backup cannot be restored', e.message);
      return;
    }
    if (!mounted) return;

    final totals = data.totals;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Restore this backup?'),
        content: Text(
          'Backup created ${DateFormatter.dateTime(data.createdAt)}\n'
          '${totals.count} deliveries\n'
          'Delivery amounts: ${CurrencyFormatter.format(totals.amount)}\n'
          'Delivery fees: ${CurrencyFormatter.format(totals.fee)}\n'
          'Total: ${CurrencyFormatter.format(totals.total)}\n\n'
          'This replaces the $_recordCount records currently on this phone. '
          'A safety backup of the current records is saved first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await _guarded(() async {
      await _backup.restore(data);
      if (mounted) _snack('Restored ${totals.count} deliveries');
    });
  }

  Future<void> _showMessage(String title, String message) => showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mirror = _backup.mirrorDirectory;
    final problems =
        [_backup.lastError, _backup.mirrorError].whereType<String>().toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const _SectionHeader('Appearance'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: ValueListenableBuilder<ThemeMode>(
              valueListenable: _scope.theme.mode,
              builder: (context, mode, _) => SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.system,
                    icon: Icon(Icons.brightness_auto_outlined),
                    label: Text('System'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    icon: Icon(Icons.light_mode_outlined),
                    label: Text('Light'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    icon: Icon(Icons.dark_mode_outlined),
                    label: Text('Dark'),
                  ),
                ],
                selected: {mode},
                onSelectionChanged: (selection) =>
                    _scope.theme.setMode(selection.first),
              ),
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: _scope.theme.useDynamicColor,
            builder: (context, enabled, _) => SwitchListTile(
              secondary: const Icon(Icons.palette_outlined),
              title: const Text('Wallpaper colors'),
              subtitle: Text(_scope.theme.wallpaperColor == null
                  ? 'Not available on this phone (needs Android 12 or newer)'
                  : 'Match the app colors to your wallpaper'),
              value: enabled && _scope.theme.wallpaperColor != null,
              onChanged: _scope.theme.wallpaperColor == null
                  ? null
                  : _scope.theme.setUseDynamicColor,
            ),
          ),
          const _SectionHeader('Backup'),
          ListTile(
            leading: const Icon(Icons.verified_outlined),
            title: const Text('Latest successful backup'),
            subtitle: Text(_lastBackup == null
                ? 'No backup yet'
                : DateFormatter.dateTime(_lastBackup!)),
          ),
          for (final problem in problems)
            ListTile(
              leading:
                  Icon(Icons.error_outline, color: theme.colorScheme.error),
              title: const Text('Backup problem'),
              subtitle: Text(problem),
            ),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: const Text('Back up now'),
            subtitle: const Text('Saves a dated copy of all records'),
            onTap: _busy ? null : _backupNow,
          ),
          ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: const Text('Backup copy folder'),
            subtitle: Text(mirror ??
                'Not set. Choose a folder such as Documents/DeliveryTrack so '
                    'backups survive uninstalling the app.'),
            onTap: _busy ? null : _chooseFolder,
            trailing: mirror == null
                ? null
                : IconButton(
                    tooltip: 'Stop copying to this folder',
                    icon: const Icon(Icons.close),
                    onPressed: _busy ? null : _clearFolder,
                  ),
          ),
          ListTile(
            leading: const Icon(Icons.share_outlined),
            title: const Text('Share backup file'),
            subtitle:
                const Text('Send a backup to Drive, email or another phone'),
            onTap: _busy ? null : _shareBackup,
          ),
          ListTile(
            leading: const Icon(Icons.restore),
            title: const Text('Restore from backup'),
            subtitle: const Text('Pick one of the backups on this phone'),
            onTap: _busy ? null : _restoreFromList,
          ),
          ListTile(
            leading: const Icon(Icons.file_open_outlined),
            title: const Text('Restore from file'),
            subtitle:
                const Text('Use a backup copied from another phone or folder'),
            onTap: _busy ? null : _restoreFromFile,
          ),
          const _SectionHeader('About'),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('DeliveryTrack'),
            subtitle: Text('$_recordCount deliveries stored on this phone. '
                'Works fully offline. No account, no cloud.'),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(
        title,
        style: theme.textTheme.titleSmall
            ?.copyWith(color: theme.colorScheme.primary),
      ),
    );
  }
}
