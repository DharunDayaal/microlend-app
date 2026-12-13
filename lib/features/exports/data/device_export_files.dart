import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:micro_lending_app/core/logging/app_logger.dart';
import 'package:micro_lending_app/core/network/api_exception.dart';
import 'package:micro_lending_app/features/exports/data/export_folder.dart';
import 'package:micro_lending_app/features/exports/domain/export_files.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// [ExportFiles] on a real phone.
///
/// - Download: `Lending Docs/<day>/` inside the app's private support folder
///   (other apps can't see it; removed on uninstall and on sign-out).
/// - Share: a copy goes to `Download/Lending Docs/<day>/` (Android, through
///   MediaStore; see MainActivity.kt) or the app's Files folder (iOS), then
///   the share sheet opens.
class DeviceExportFiles implements ExportFiles {
  /// [privateDir], [publicDir] and [now] are for tests.
  DeviceExportFiles({this.privateDir, this.publicDir, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  /// Test overrides for the private and the shared folder.
  final Future<String> Function()? privateDir;
  final Future<String> Function()? publicDir;
  final DateTime Function() _now;

  static const _storage = MethodChannel('thavanai/storage');

  // No auth interceptor on purpose: the signed link must not carry our token.
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(minutes: 3),
    ),
  );

  Future<String> _private() async =>
      await privateDir?.call() ?? (await getApplicationSupportDirectory()).path;

  @override
  Future<String> download(
    String url,
    String fileName, {
    void Function(double? progress)? onProgress,
  }) async {
    final dir = Directory(ExportFolder.dayPath(await _private(), _now()));
    await dir.create(recursive: true);
    final path = ExportFolder.uniquePath(
      dir.path,
      ExportFolder.safeName(fileName),
    );

    // written under a temporary name, so a half-finished download never
    // shows up as a real file
    final part = File('$path.part');
    try {
      await _dio.download(
        url,
        part.path,
        onReceiveProgress: (received, total) =>
            onProgress?.call(total > 0 ? received / total : null),
      );
    } on DioException {
      await _delete(part);
      throw const ApiException(
        message:
            'The download did not finish. Check your connection and try again.',
        code: 'DOWNLOAD_FAILED',
      );
    }

    if (!await part.exists() || await part.length() == 0) {
      await _delete(part);
      throw const ApiException(
        message: 'The downloaded file is empty. Try again.',
        code: 'DOWNLOAD_EMPTY',
      );
    }
    await part.rename(path);
    return path;
  }

  static Future<void> _delete(FileSystemEntity f) async {
    try {
      if (await f.exists()) await f.delete(recursive: true);
    } on FileSystemException {
      // nothing to clean up
    }
  }

  @override
  bool exists(String path) => File(path).existsSync();

  @override
  Future<void> open(String path) async {
    final r = await OpenFilex.open(path);
    if (r.type != ResultType.done) await share(path); // no app for this type
  }

  @override
  Future<String> share(String path) async {
    final saved = await saveCopy(path);
    await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
    return saved;
  }

  /// The copy that Share leaves on the phone. The day folder is the one the
  /// file was downloaded on.
  Future<String> saveCopy(String path) async {
    final file = File(path);
    final day = file.parent.uri.pathSegments.where((s) => s.isNotEmpty).last;
    final name = file.uri.pathSegments.last;
    final folder = '${ExportFolder.rootName}/$day';

    final publicDir = this.publicDir;
    if (publicDir != null || !Platform.isAndroid) {
      // iOS (and tests): the app's Documents folder, shown in the Files app
      final base =
          await publicDir?.call() ??
          (await getApplicationDocumentsDirectory()).path;
      final dir = Directory('$base/$folder');
      await dir.create(recursive: true);
      final target = ExportFolder.uniquePath(dir.path, name);
      await file.copy(target);
      return '$folder/${target.split('/').last}';
    }

    final access = await _storage.invokeMethod<String>('ensureWriteAccess');
    if (access != 'granted') {
      throw ApiException(
        message: 'Storage permission is needed to save a copy.',
        code: access == 'blocked' ? 'STORAGE_BLOCKED' : 'STORAGE_DENIED',
      );
    }
    try {
      final saved = await _storage.invokeMethod<String>('saveToDownloads', {
        'source': path,
        'folder': folder,
        'name': name,
        'mime': mimeFor(name),
      });
      return saved ?? 'Download/$folder/$name';
    } on PlatformException catch (e) {
      AppLogger.error('Saving a copy to Downloads failed', error: e);
      throw const ApiException(
        message: 'Could not save a copy to Downloads.',
        code: 'SAVE_FAILED',
      );
    }
  }

  static String mimeFor(String name) {
    final ext = name.split('.').last.toLowerCase();
    return switch (ext) {
      'xlsx' =>
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'csv' => 'text/csv',
      'pdf' => 'application/pdf',
      _ => 'application/octet-stream',
    };
  }

  @override
  Future<void> openStorageSettings() async {
    if (Platform.isAndroid) {
      await _storage.invokeMethod<void>('openAppSettings');
    }
  }

  @override
  Future<void> deleteFile(String path) => _delete(File(path));

  @override
  Future<void> deleteAll() async {
    try {
      await _delete(Directory('${await _private()}/${ExportFolder.rootName}'));
    } catch (e) {
      AppLogger.warning('Could not delete downloaded exports', error: e);
    }
  }
}
