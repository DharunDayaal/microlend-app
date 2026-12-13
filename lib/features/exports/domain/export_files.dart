/// Saving, opening and sharing an export file on this device.
///
/// Downloads stay private to the app (`Lending Docs/<day>/` in its own
/// folder) and are deleted on sign-out. Only Share puts a copy where other
/// apps can see it.
abstract interface class ExportFiles {
  /// Saves [url] as [fileName] privately; returns the local path. Throws
  /// `ApiException` with code DOWNLOAD_FAILED or DOWNLOAD_EMPTY.
  Future<String> download(
    String url,
    String fileName, {
    void Function(double? progress)? onProgress,
  });

  /// Whether a previously downloaded file is still there.
  bool exists(String path);

  /// Opens the file in another app, or shares it when none can open it.
  Future<void> open(String path);

  /// Saves a copy to the phone's Downloads (Android) or the Files app
  /// (iOS), then opens the share sheet. Returns where the copy went, e.g.
  /// `Download/Lending Docs/2026-11-25/report.pdf`. Throws `ApiException`
  /// STORAGE_DENIED, or STORAGE_BLOCKED when only Settings can allow it.
  Future<String> share(String path);

  /// The app's page in the phone's Settings (to allow storage).
  Future<void> openStorageSettings();

  /// Deletes one downloaded file (the export stays on the server and can be
  /// downloaded again).
  Future<void> deleteFile(String path);

  /// Sign-out: deletes every downloaded file.
  Future<void> deleteAll();
}
