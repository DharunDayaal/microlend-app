import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:micro_lending_app/core/storage/data_cipher.dart';
import 'package:micro_lending_app/core/storage/session_storage.dart';
import 'package:micro_lending_app/shared/session/models/user_role.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late MemoryDataKey key;
  setUp(() {
    key = MemoryDataKey();
    SharedPreferences.setMockInitialValues({});
  });

  final user = AdminUser.fromJson({
    'id': 'u1',
    'user_name': 'Kavya Ramesh',
    'phone_number': '9876543210',
    'email': 'kavya@example.com',
    'role': 'ADMIN',
  });

  SessionStorage storage() => SessionStorage(DataCipher(key));

  test('saves encrypted: no phone or email in plain text', () async {
    await storage().save(user);
    final prefs = await SharedPreferences.getInstance();
    final all = prefs.getKeys().map((k) => '${prefs.get(k)}').join();
    expect(all, isNot(contains('9876543210')));
    expect(all, isNot(contains('kavya@example.com')));

    final read = await storage().read(); // a new instance, same key
    expect(read!.phoneNumber, '9876543210');
    expect(read.email, 'kavya@example.com');
  });

  test('a profile saved before encryption is kept and sealed', () async {
    SharedPreferences.setMockInitialValues({
      'session_user_v1': jsonEncode(user.toJson()),
    });
    final read = await storage().read();
    expect(read!.id, 'u1'); // still signed in after the update

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('session_user_v1'), isNull); // plain copy gone
    expect((await storage().read())!.id, 'u1'); // now from the sealed copy
  });

  test('another key (e.g. a restored backup) reads as signed out', () async {
    await storage().save(user);
    key = MemoryDataKey(); // a different key
    expect(await storage().read(), isNull);
  });

  test('clear removes both the sealed and the plain copy', () async {
    SharedPreferences.setMockInitialValues({'session_user_v1': '{}'});
    await storage().save(user);
    await storage().clear();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
  });
}
