import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:micro_lending_app/core/storage/data_cipher.dart';
import 'package:micro_lending_app/features/loans/data/file_payment_outbox_store.dart';
import 'package:micro_lending_app/features/loans/domain/entities/pending_payment.dart';

PendingPayment p(String key) => PendingPayment(
  key: key,
  collectorId: 'u1',
  loanId: 'loan-kavya',
  weekNumber: 3,
  amount: 500,
  weekTarget: 500,
  collectedAt: DateTime(2026, 11, 25, 10),
);

void main() {
  late Directory tmp;
  late MemoryDataKey key;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('outbox_');
    key = MemoryDataKey();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  FilePaymentOutboxStore store() =>
      FilePaymentOutboxStore(DataCipher(key), directory: () async => tmp);
  File file() => File('${tmp.path}/payment_outbox_v1.json');

  test('the queue on disk is encrypted and reads back', () async {
    await store().write([p('a'), p('b')]);
    final raw = file().readAsBytesSync();
    expect(DataCipher.isSealed(raw), true);
    expect(
      latin1.decode(raw, allowInvalid: true),
      isNot(contains('loan-kavya')),
    );
    expect((await store().read()).map((e) => e.key), ['a', 'b']);
  });

  test(
    'a plain queue from before encryption is read, then saved encrypted',
    () async {
      file().writeAsStringSync(jsonEncode([p('old').toJson()]));
      final s = store();
      final read = await s.read();
      expect(read.single.key, 'old');
      await s.write(read);
      expect(DataCipher.isSealed(file().readAsBytesSync()), true);
    },
  );

  test('a queue that cannot be decrypted is kept aside, not deleted', () async {
    await store().write([p('a')]);
    key = MemoryDataKey(); // the key is gone (e.g. restored on another phone)
    expect(await store().read(), isEmpty);
    final kept = tmp.listSync().where((f) => f.path.contains('undecryptable'));
    expect(kept, hasLength(1)); // still there for investigation
  });

  test('flags survive the round trip', () async {
    await store().write([
      p('a').copyWith(flags: ['WEEK_ALREADY_PAID']),
    ]);
    expect((await store().read()).single.flags, ['WEEK_ALREADY_PAID']);
  });
}
