import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:micro_lending_app/core/logging/app_logger.dart';
import 'package:micro_lending_app/core/storage/data_cipher.dart';
import 'package:micro_lending_app/features/loans/domain/entities/pending_payment.dart';
import 'package:micro_lending_app/features/loans/domain/payment_outbox_store.dart';
import 'package:path_provider/path_provider.dart';

/// Keeps the queue in an encrypted file ([DataCipher], AES-256-GCM) in the
/// app's private support folder. Each write goes to a temp file first and is
/// then renamed over the old one, so a crash mid-write never leaves a
/// half-written queue.
class FilePaymentOutboxStore implements PaymentOutboxStore {
  FilePaymentOutboxStore(
    this._cipher, {
    Future<Directory> Function()? directory,
  }) : _directory = directory ?? getApplicationSupportDirectory;

  final DataCipher _cipher;
  final Future<Directory> Function() _directory;
  static const _name = 'payment_outbox_v1.json';

  Future<File> _file() async => File('${(await _directory()).path}/$_name');

  @override
  Future<List<PendingPayment>> read() async {
    final file = await _file();
    if (!await file.exists()) return [];
    final bytes = await file.readAsBytes();

    final String json;
    try {
      // files from before encryption are plain; the next write encrypts them
      json = DataCipher.isSealed(bytes)
          ? await _cipher.openString(bytes)
          : utf8.decode(bytes);
    } on SecretBoxAuthenticationError catch (e, st) {
      // The key is gone (e.g. data restored onto another phone): it can't be
      // opened here. Keep the file for investigation, start a new queue.
      AppLogger.error('Payment queue cannot be decrypted', error: e, stack: st);
      await file.rename(
        '${file.path}.undecryptable-${DateTime.now().millisecondsSinceEpoch}',
      );
      return [];
    }

    try {
      final list = jsonDecode(json) as List;
      return [
        for (final e in list)
          PendingPayment.fromJson(e as Map<String, dynamic>),
      ];
    } catch (e, st) {
      // Never delete it: it may be the only record of collected money.
      AppLogger.error('Unreadable payment queue', error: e, stack: st);
      await file.copy('${file.path}.corrupt');
      return [];
    }
  }

  @override
  Future<void> write(List<PendingPayment> payments) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final sealed = await _cipher.sealString(
      jsonEncode([for (final p in payments) p.toJson()]),
    );
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(sealed, flush: true);
    await tmp.rename(file.path);
  }
}
