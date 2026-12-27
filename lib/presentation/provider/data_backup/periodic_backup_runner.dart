import 'dart:io';

import 'package:boorusphere/data/repository/setting/entity/setting.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/provider/data_backup/backup_cipher.dart';
import 'package:boorusphere/presentation/provider/data_backup/data_backup.dart';
import 'package:boorusphere/presentation/provider/data_backup/entity/backup_option.dart';
import 'package:boorusphere/presentation/provider/data_backup/telegram_backup_service.dart';
import 'package:boorusphere/presentation/provider/settings/periodic_backup_state.dart';
import 'package:boorusphere/utils/logger.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Drives the periodic backup from the moments the app is actually running.
///
/// Nothing schedules the work while the app is closed, so the interval is
/// checked when the app boots and every time it comes back to the foreground:
/// a backup that came due while the app was away runs on the next resume.
final periodicBackupRunnerProvider = Provider<PeriodicBackupRunner>(
  PeriodicBackupRunner.new,
);

class PeriodicBackupRunner {
  PeriodicBackupRunner(this._ref);

  final Ref _ref;

  /// Set while a run is in flight. A resume can land in the middle of a slow
  /// backup, and two overlapping runs would write the same archive into the
  /// same folder while both read the same boxes.
  bool _running = false;

  /// Backs up when the setting is on and the last backup is older than the
  /// configured frequency. Safe to call on every boot and resume: it returns
  /// without touching anything when the interval has not elapsed.
  Future<void> maybeRun() async {
    if (_running) return;

    final setting = _ref.read(periodicBackupSettingStateProvider);
    if (!setting.enabled) return;

    final settings = _ref.read(settingsRepoProvider);
    final telegramReady =
        setting.telegramEnabled &&
        _ref
            .read(periodicBackupSettingStateProvider.notifier)
            .isTelegramConfigured;
    final pendingPath = settings.get(Setting.telegramPendingBackupPath, or: '');
    final pending = pendingPath.isEmpty ? null : File(pendingPath);
    final last = setting.lastBackupTime;
    final due =
        last == null ||
        DateTime.now().difference(last) >= setting.frequency.duration;
    if (!due && (!telegramReady || pending == null)) return;

    // A backup written from a stand-in box would state that the source held
    // nothing for that store. The notifier refuses that run; skipping here
    // keeps the refusal out of the UI on every boot and resume.
    if (!_ref.read(dataBackupStateProvider.notifier).storageAvailable) {
      mainLog.w(
        'PeriodicBackup: skipped, storage is unavailable in this session',
      );
      return;
    }

    final passphrase = setting.backupPassphrase;
    // An encrypted backup without its passphrase would have to fall back to a
    // plain ZIP, which puts the user's data unencrypted into a shared folder.
    if (setting.encryptBackup && passphrase.isEmpty) {
      mainLog.w(
        'PeriodicBackup: skipped, encryption is on but no passphrase is stored',
      );
      return;
    }

    _running = true;
    try {
      // The run reports its own failures and stamps the last backup time, so
      // a failed one is retried on the next resume instead of being counted
      // as done.
      final backupState = _ref.read(dataBackupStateProvider.notifier);
      File? backupFile;
      if (due) {
        backupFile = await backupState.runScheduledBackup(
          option: const BackupOption(),
          passphrase: setting.encryptBackup ? passphrase : null,
          queueTelegram: telegramReady,
        );
      }
      if (backupFile == null && telegramReady && pending != null) {
        backupFile = pending.existsSync()
            ? pending
            : await backupState.runScheduledBackup(
                option: const BackupOption(),
                passphrase: setting.encryptBackup ? passphrase : null,
                queueTelegram: true,
              );
      }
      if (backupFile != null && telegramReady) {
        var retainedPath = backupFile.path;
        backupState.retainUploadingArchive(retainedPath);
        try {
          if (setting.encryptBackup &&
              !await _sealedWithPassphrase(backupFile, passphrase)) {
            backupState.releaseUploadingArchive(retainedPath);
            backupFile = await backupState.runScheduledBackup(
              option: const BackupOption(),
              passphrase: passphrase,
              queueTelegram: true,
            );
            if (backupFile == null) return;
            retainedPath = backupFile.path;
            backupState.retainUploadingArchive(retainedPath);
          }
          final current = _ref.read(periodicBackupSettingStateProvider);
          if (!current.enabled ||
              !current.telegramEnabled ||
              current.encryptBackup != setting.encryptBackup ||
              (current.encryptBackup &&
                  current.backupPassphrase != passphrase)) {
            return;
          }
          final result = await _ref
              .read(telegramBackupServiceProvider.notifier)
              .sendBackupFile(backupFile);
          if (result != TelegramResult.success) {
            mainLog.w('PeriodicBackup: Telegram upload failed ($result)');
          } else {
            await backupState.clearPendingArchive(backupFile.path);
          }
        } finally {
          backupState.releaseUploadingArchive(retainedPath);
        }
      }
    } finally {
      _running = false;
    }
  }

  Future<bool> _sealedWithPassphrase(File file, String passphrase) async {
    try {
      final bytes = await file.readAsBytes();
      if (!BackupCipher.isEncrypted(bytes)) return false;
      await BackupCipher.decryptAsync(bytes, passphrase);
      return true;
    } on Object {
      return false;
    }
  }
}
