import 'package:app_smarana/features/auth/services/google_auth_service.dart';
import 'package:app_smarana/features/backup/models/backup_snapshot.dart';
import 'package:app_smarana/features/backup/services/drive_backup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuth implements GoogleAuthService {
  String? token = 'token';

  @override
  Future<String?> driveAccessToken({required bool interactive}) async => token;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDriveApi implements DriveAppDataApi {
  DriveFileInfo? remote;
  String? remoteContent;
  int saveCount = 0;
  DateTime nextModified = DateTime.utc(2024, 1, 1);

  @override
  Future<DriveFileInfo?> findBackup(String accessToken) async => remote;

  @override
  Future<DriveFileInfo> saveBackup(
    String accessToken, {
    String? fileId,
    required String content,
  }) async {
    saveCount++;
    remoteContent = content;
    nextModified = nextModified.add(const Duration(minutes: 1));
    remote = DriveFileInfo(id: fileId ?? 'file-1', modifiedTime: nextModified);
    return remote!;
  }

  @override
  Future<String> downloadBackup(String accessToken, String fileId) async =>
      remoteContent!;
}

void main() {
  late _FakeAuth auth;
  late _FakeDriveApi api;
  late DriveBackupService service;
  late SharedPreferences prefs;

  Future<DriveBackupService> build({
    Map<String, Object> initial = const {},
  }) async {
    SharedPreferences.setMockInitialValues(initial);
    prefs = await SharedPreferences.getInstance();
    return DriveBackupService(
      api: api,
      auth: auth,
      getPreferences: () async => prefs,
      now: () => DateTime.utc(2024, 2, 1),
      rescheduleReminders: () async {},
    );
  }

  setUp(() {
    auth = _FakeAuth();
    api = _FakeDriveApi();
  });

  test(
    'backUpNow reports a conflict when Drive changed after the last sync',
    () async {
      service = await build(initial: {'themeMode': 'dark'});
      await service.backUpNow();

      api.nextModified = api.nextModified.add(const Duration(days: 1));
      api.remote = DriveFileInfo(id: 'file-1', modifiedTime: api.nextModified);

      await expectLater(
        service.backUpNow(),
        throwsA(isA<DriveBackupConflictException>()),
      );
      expect(api.saveCount, 1);

      await service.backUpNow(overwriteRemote: true);
      expect(api.saveCount, 2);
    },
  );

  test(
    'automatic backup skips the upload when local data is unchanged',
    () async {
      service = await build(initial: {'themeMode': 'dark'});
      await prefs.setBool('driveAutoBackupEnabled', true);
      await service.backUpNow();
      expect(api.saveCount, 1);

      await service.runAutomaticBackupIfNeeded();
      expect(api.saveCount, 1);

      await prefs.setString('themeMode', 'light');
      await service.runAutomaticBackupIfNeeded();
      expect(api.saveCount, 2);
    },
  );

  test('restore writes the backed-up values into local preferences', () async {
    service = await build(initial: {'themeMode': 'dark'});
    await service.backUpNow();

    await prefs.setString('themeMode', 'light');
    await prefs.setString('colorTheme', 'ocean');

    await service.restore();

    expect(prefs.getString('themeMode'), 'dark');
    expect(prefs.getString('colorTheme'), isNull);
  });

  test('restore fails clearly when no backup exists', () async {
    service = await build();

    await expectLater(service.restore(), throwsA(isA<DriveBackupException>()));
  });

  test('snapshots exclude device-specific keys', () async {
    SharedPreferences.setMockInitialValues({
      'themeMode': 'dark',
      'my_day_tasks_v1': '[{"id":"task-1"}]',
      'appProfileMobile_local_profile': '+91 98765 43210',
      'reminderNotificationIds': '[1,2]',
      'appProfileAvatar_user': 'local-path',
    });
    prefs = await SharedPreferences.getInstance();

    final snapshot = BackupSnapshot.capture(prefs);

    expect(snapshot.data.keys, contains('themeMode'));
    expect(snapshot.data.keys, contains('my_day_tasks_v1'));
    expect(snapshot.data.keys, contains('appProfileMobile_local_profile'));
    expect(snapshot.data.keys, isNot(contains('reminderNotificationIds')));
    expect(snapshot.data.keys, isNot(contains('appProfileAvatar_user')));
  });
}
