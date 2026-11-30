import 'package:flutter_riverpod/flutter_riverpod.dart';

/// When the saved server data on screen was saved, or null when the last
/// answer was fresh. Fed by `ApiClient.onServed` (wired in bootstrap).
final savedDataProvider = NotifierProvider<SavedData, DateTime?>(SavedData.new);

class SavedData extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  /// [savedAt] null: a fresh answer arrived.
  void served(DateTime? savedAt) {
    if (savedAt == state) return;
    state = savedAt;
  }
}
