import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:micro_lending_app/core/logging/app_logger.dart';
import 'package:micro_lending_app/core/storage/data_cipher.dart';
import 'package:path_provider/path_provider.dart';

/// A saved server answer and when it was saved.
@immutable
class SavedAnswer {
  final dynamic data;
  final DateTime savedAt;
  const SavedAnswer(this.data, this.savedAt);
}

/// The last good answer to each GET, so screens still open offline.
abstract interface class ResponseCache {
  Future<SavedAnswer?> read(String key);
  Future<void> write(String key, dynamic data);

  /// Called on sign-out: nothing from this account may stay behind.
  Future<void> clear();
}

/// One encrypted file ([DataCipher]) per request in the app's private
/// support folder (never shared storage). Keeps at most [maxEntries],
/// dropping the oldest.
class FileResponseCache implements ResponseCache {
  FileResponseCache(
    this._cipher, {
    Future<Directory> Function()? directory,
    this.maxEntries = 400,
    DateTime Function()? now,
  }) : _directory = directory ?? getApplicationSupportDirectory,
       _now = now ?? DateTime.now;

  final DataCipher _cipher;
  final Future<Directory> Function() _directory;
  final DateTime Function() _now;
  final int maxEntries;
  int _writes = 0;

  /// Answers still being written, so a read right after a write (before it
  /// reaches the disk) still finds them.
  final Map<String, SavedAnswer> _writing = {};

  Future<Directory> _dir() async =>
      Directory('${(await _directory()).path}/http_cache');

  /// FNV-1a: a stable file name for any URL (String.hashCode can change
  /// between runs). The name reveals nothing about the request.
  static String fileNameFor(String key) {
    var h = 0xcbf29ce484222325;
    for (final b in utf8.encode(key)) {
      h ^= b;
      h = (h * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return '${h.toUnsigned(64).toRadixString(16)}.bin';
  }

  @override
  Future<SavedAnswer?> read(String key) async {
    final pending = _writing[key];
    if (pending != null) return pending;
    File? f;
    try {
      f = File('${(await _dir()).path}/${fileNameFor(key)}');
      if (!await f.exists()) return null;
      final bytes = await f.readAsBytes();
      if (!DataCipher.isSealed(bytes)) {
        await f.delete(); // not ours (or from before encryption)
        return null;
      }
      final entry =
          jsonDecode(await _cipher.openString(bytes)) as Map<String, dynamic>;
      if (entry['key'] != key) return null; // hash collision
      return SavedAnswer(
        entry['data'],
        DateTime.fromMillisecondsSinceEpoch(entry['at'] as int),
      );
    } catch (e) {
      // can't be opened (changed, or a lost key): only offline viewing is
      // affected, so drop it
      AppLogger.warning('Offline cache read failed', error: e);
      try {
        await f?.delete();
      } catch (_) {}
      return null;
    }
  }

  @override
  Future<void> write(String key, dynamic data) async {
    final saved = SavedAnswer(data, _now());
    _writing[key] = saved;
    try {
      final dir = await _dir();
      await dir.create(recursive: true);
      final f = File('${dir.path}/${fileNameFor(key)}');
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsBytes(
        await _cipher.sealString(
          jsonEncode({
            'key': key,
            'at': saved.savedAt.millisecondsSinceEpoch,
            'data': data,
          }),
        ),
      );
      await tmp.rename(f.path);
      if (++_writes % 50 == 0) await _trim(dir);
    } catch (e) {
      // only offline viewing is affected
      AppLogger.warning('Offline cache write failed', error: e);
    } finally {
      // a newer write of the same key may still be going
      if (identical(_writing[key], saved)) _writing.remove(key);
    }
  }

  Future<void> _trim(Directory dir) async {
    final files = dir.listSync().whereType<File>().toList();
    if (files.length <= maxEntries) return;
    files.sort((a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()));
    for (final f in files.take(files.length - maxEntries)) {
      await f.delete();
    }
  }

  @override
  Future<void> clear() async {
    _writing.clear();
    try {
      final dir = await _dir();
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (e) {
      AppLogger.warning('Offline cache clear failed', error: e);
    }
  }
}
