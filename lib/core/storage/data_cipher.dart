import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where the data key lives. Override in tests with [MemoryDataKey].
abstract interface class DataKeyStore {
  /// The key's bytes, or null when none was made yet.
  Future<List<int>?> read();
  Future<void> write(List<int> key);
}

/// The key in the Android Keystore / iOS Keychain. Readable after the
/// phone's first unlock (not only while unlocked), so background sync on a
/// locked phone can still read the queue. Never leaves this device.
class SecureDataKeyStore implements DataKeyStore {
  const SecureDataKeyStore();

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );
  static const _name = 'local_data_key_v1';

  @override
  Future<List<int>?> read() async {
    final v = await _storage.read(key: _name);
    return v == null ? null : base64Decode(v);
  }

  @override
  Future<void> write(List<int> key) =>
      _storage.write(key: _name, value: base64Encode(key));
}

class MemoryDataKey implements DataKeyStore {
  List<int>? key;
  @override
  Future<List<int>?> read() async => key;
  @override
  Future<void> write(List<int> k) async => key = k;
}

/// AES-256-GCM for files the app keeps on the phone (payment queue, saved
/// server answers). GCM also detects tampering: a changed file won't open.
///
/// File layout: `TVE1` (4 bytes) + nonce (12) + ciphertext + MAC (16).
class DataCipher {
  DataCipher(this._keys);

  final DataKeyStore _keys;
  final _aes = AesGcm.with256bits();
  Future<SecretKey>? _key;

  static final magic = ascii.encode('TVE1');

  Future<SecretKey> _secret() => _key ??= () async {
    var bytes = await _keys.read();
    if (bytes == null || bytes.length != 32) {
      final r = Random.secure();
      bytes = List<int>.generate(32, (_) => r.nextInt(256));
      await _keys.write(bytes);
    }
    return SecretKey(bytes);
  }();

  /// True for data written by [seal] (older plain files return false).
  static bool isSealed(List<int> data) {
    if (data.length < magic.length + 12 + 16) return false;
    for (var i = 0; i < magic.length; i++) {
      if (data[i] != magic[i]) return false;
    }
    return true;
  }

  Future<Uint8List> seal(List<int> plain) async {
    final box = await _aes.encrypt(plain, secretKey: await _secret());
    // one copy into the result, no intermediate lists
    return (BytesBuilder(copy: false)
          ..add(magic)
          ..add(box.nonce)
          ..add(box.cipherText)
          ..add(box.mac.bytes))
        .takeBytes();
  }

  /// Throws [SecretBoxAuthenticationError] if the data was changed or the
  /// key is not the one it was sealed with.
  Future<List<int>> open(List<int> sealed) async {
    // views, not copies: the parts are only read
    final all = sealed is Uint8List ? sealed : Uint8List.fromList(sealed);
    final body = Uint8List.sublistView(all, magic.length);
    final box = SecretBox(
      Uint8List.sublistView(body, 12, body.length - 16),
      nonce: Uint8List.sublistView(body, 0, 12),
      mac: Mac(Uint8List.sublistView(body, body.length - 16)),
    );
    return _aes.decrypt(box, secretKey: await _secret());
  }

  Future<Uint8List> sealString(String s) => seal(utf8.encode(s));
  Future<String> openString(List<int> sealed) async =>
      utf8.decode(await open(sealed));
}
