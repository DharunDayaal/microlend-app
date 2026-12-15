import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:micro_lending_app/core/network/api_client.dart';
import 'package:micro_lending_app/core/network/api_exception.dart';
import 'package:micro_lending_app/core/network/response_cache.dart';
import 'package:micro_lending_app/core/storage/data_cipher.dart';

/// Answers each request with the next entry: a status code and body, null
/// for "no connection", or a Completer to answer later.
class _Adapter implements HttpClientAdapter {
  final List<Object?> answers;
  int calls = 0;
  _Adapter(this.answers);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    var next = answers.removeAt(0);
    if (next is Completer<(int, String)>) next = await next.future;
    if (next == null) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    final (status, body) = next as (int, String);
    return ResponseBody.fromString(
      body,
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory tmp;
  late DataCipher cipher;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('http_cache_');
    cipher = DataCipher(MemoryDataKey());
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  FileResponseCache cache({int max = 400, DateTime? at}) => FileResponseCache(
    cipher,
    directory: () async => tmp,
    maxEntries: max,
    now: at == null ? null : () => at,
  );

  (ApiClient, _Adapter, List<DateTime?>) client(
    List<Object?> answers,
    ResponseCache store, {
    ConnectionHint hint = ConnectionHint.good,
  }) {
    final adapter = _Adapter(answers);
    final served = <DateTime?>[];
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
      ..httpClientAdapter = adapter;
    final api = ApiClient.withDio(dio)
      ..cache = store
      ..connection = (() => hint)
      ..onServed = served.add
      ..weakFallbackAfter = const Duration(milliseconds: 50);
    return (api, adapter, served);
  }

  group('FileResponseCache', () {
    test('keeps, reads back (with when it was saved) and clears', () async {
      final at = DateTime(2026, 11, 25, 9, 30);
      final c = cache(at: at);
      await c.write('/loans?page=1', {'n': 1});
      final saved = await cache().read('/loans?page=1'); // from disk
      expect(saved!.data, {'n': 1});
      expect(saved.savedAt, at);
      expect(await c.read('/loans?page=2'), isNull);
      await c.clear();
      expect(await c.read('/loans?page=1'), isNull);
    });

    test('a large answer (decoded off the UI thread) reads back', () async {
      final rows = [
        for (var i = 0; i < 2000; i++) {'id': i, 'name': 'Borrower $i'},
      ];
      await cache().write('/loans/list', {'rows': rows});
      final saved = await cache().read('/loans/list'); // from disk
      expect(saved!.data, {'rows': rows});
    });

    test('a write that started before clear() is not kept', () async {
      final c = cache();
      final gen = c.generation;
      await c.clear();
      await c.write('/me', {'v': 1}, generation: gen);
      expect(await c.read('/me'), isNull);
      await c.write('/me', {'v': 2}); // current generation: kept
      expect((await c.read('/me'))!.data, {'v': 2});
    });

    test(
      'files on disk are encrypted: no borrower data in plain text',
      () async {
        await cache().write('/users/1', {'customer_name': 'Kavya Ramesh'});
        final file =
            Directory('${tmp.path}/http_cache').listSync().single as File;
        final bytes = file.readAsBytesSync();
        expect(DataCipher.isSealed(bytes), true);
        expect(
          latin1.decode(bytes, allowInvalid: true),
          isNot(contains('Kavya')),
        );
      },
    );

    test(
      'a changed file or another key reads as missing (and is removed)',
      () async {
        await cache().write('/a', {'v': 1});
        final file =
            Directory('${tmp.path}/http_cache').listSync().single as File;
        final bytes = file.readAsBytesSync()..[20] ^= 0xff; // tamper
        file.writeAsBytesSync(bytes);
        expect(await cache().read('/a'), isNull);
        expect(file.existsSync(), false);

        await cache().write('/b', {'v': 2});
        cipher = DataCipher(MemoryDataKey()); // a different key
        expect(await cache().read('/b'), isNull);
      },
    );

    test('old plain files from before encryption are ignored', () async {
      final dir = Directory('${tmp.path}/http_cache')..createSync();
      File('${dir.path}/${FileResponseCache.fileNameFor('/x')}')
          .writeAsStringSync('{"key":"/x","at":0,"data":1}');
      expect(await cache().read('/x'), isNull);
    });

    test('drops the oldest answers past the limit', () async {
      final c = cache(max: 10);
      for (var i = 0; i < 50; i++) {
        await c.write('/k$i', i);
      }
      final files = Directory('${tmp.path}/http_cache').listSync();
      expect(files.length, lessThanOrEqualTo(10));
      expect((await c.read('/k49'))!.data, 49); // the newest stays
    });
  });

  group('ApiClient GET', () {
    test('online: a failure falls back to the saved answer', () async {
      final (api, _, served) = client([(200, '{"v":1}'), null], cache());
      expect(await api.get('/loans', query: {'page': 1}), {'v': 1});
      expect(await api.get('/loans', query: {'page': 1}), {'v': 1});
      expect(served.first, isNull); // first was fresh
      expect(served.last, isNotNull); // then saved, with its time
    });

    test('offline: the saved answer at once, no network wait', () async {
      final store = cache();
      await store.write(ApiClient.cacheKey('/loans', null), {'v': 1});
      final (api, adapter, served) = client(
        [],
        store,
        hint: ConnectionHint.offline,
      );
      expect(await api.get('/loans'), {'v': 1});
      expect(adapter.calls, 0);
      expect(served.single, isNotNull);
    });

    test('offline without a saved answer still tries the network', () async {
      final (api, adapter, _) = client(
        [(200, '{"v":2}')],
        cache(),
        hint: ConnectionHint.offline,
      );
      expect(await api.get('/loans'), {'v': 2});
      expect(adapter.calls, 1);
    });

    test(
      'weak: a slow server shows the saved answer, then refreshes it',
      () async {
        final store = cache();
        await store.write(ApiClient.cacheKey('/loans', null), {'v': 'old'});
        final late = Completer<(int, String)>();
        final (api, _, served) = client(
          [late],
          store,
          hint: ConnectionHint.weak,
        );
        expect(await api.get('/loans'), {'v': 'old'}); // after 50 ms
        expect(served.single, isNotNull);

        late.complete((200, '{"v":"new"}')); // the request kept going
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect((await store.read(ApiClient.cacheKey('/loans', null)))!.data, {
          'v': 'new',
        });
        expect(served.last, isNull); // fresh again
      },
    );

    test('an answer that arrives after sign-out is not saved', () async {
      final store = cache();
      final answer = Completer<(int, String)>();
      final (api, _, _) = client([answer], store);
      final pending = api.get('/users/today-summary');

      await store.clear(); // signed out while the request was in flight
      answer.complete((200, '{"v":"previous account"}'));
      await pending;
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(await store.read('/users/today-summary'), isNull);
    });

    test('weak: a quick answer is used as normal', () async {
      final store = cache();
      await store.write('/loans', {'v': 'old'});
      final (api, _, _) = client(
        [(200, '{"v":"new"}')],
        store,
        hint: ConnectionHint.weak,
      );
      expect(await api.get('/loans'), {'v': 'new'});
    });

    test('without a saved answer the network error comes through', () async {
      final (api, _, _) = client([null], cache());
      await expectLater(
        api.get('/loans'),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'NO_INTERNET'),
        ),
      );
    });

    test('a server error is never hidden by the saved answer', () async {
      final (api, _, _) = client([
        (200, '{"v":1}'),
        (500, '{"message":"boom"}'),
      ], cache());
      await api.get('/loans');
      await expectLater(
        api.get('/loans'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 500)),
      );
    });

    test('requests without a token are never kept', () async {
      final (api, _, _) = client([(200, '{"v":1}'), null], cache());
      await api.get('/public', auth: false);
      await expectLater(
        api.get('/public', auth: false),
        throwsA(isA<ApiException>()),
      );
    });

    test('each request reports how it ended', () async {
      final seen = <String>[];
      final (api, _, _) = client([(200, '{}'), (404, '{}'), null], cache());
      api.onResult = (_, e) => seen.add(e == null ? 'ok' : '${e.statusCode}');
      await api.get('/a');
      await expectLater(api.get('/b'), throwsA(isA<ApiException>()));
      await expectLater(api.get('/c'), throwsA(isA<ApiException>()));
      expect(seen, ['ok', '404', 'null']);
    });

    test('the same query in any order is the same saved answer', () {
      expect(
        ApiClient.cacheKey('/x', {'b': 2, 'a': 1}),
        ApiClient.cacheKey('/x', {'a': 1, 'b': 2}),
      );
    });
  });
}
