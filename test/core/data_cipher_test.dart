import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:micro_lending_app/core/storage/data_cipher.dart';

void main() {
  test('round trip, and the same text never encrypts the same twice', () async {
    final c = DataCipher(MemoryDataKey());
    final a = await c.sealString('₹500 from Kavya');
    final b = await c.sealString('₹500 from Kavya');
    expect(await c.openString(a), '₹500 from Kavya');
    expect(a, isNot(b)); // fresh nonce each time
    expect(DataCipher.isSealed(a), true);
    expect(DataCipher.isSealed(utf8.encode('[{"key":"x"}]')), false);
  });

  test('the key is made once and kept in the key store', () async {
    final store = MemoryDataKey();
    final sealed = await DataCipher(store).sealString('x');
    expect(store.key, hasLength(32)); // AES-256
    // a new cipher (e.g. after a restart) uses the saved key
    expect(await DataCipher(store).openString(sealed), 'x');
  });

  test(
    'another key or a changed byte fails instead of returning garbage',
    () async {
      final sealed = await DataCipher(MemoryDataKey()).sealString('secret');
      await expectLater(
        DataCipher(MemoryDataKey()).openString(sealed),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
      final store = MemoryDataKey();
      final c = DataCipher(store);
      final ok = await c.sealString('secret');
      ok[ok.length - 20] ^= 0x01;
      await expectLater(
        c.openString(ok),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
    },
  );
}
