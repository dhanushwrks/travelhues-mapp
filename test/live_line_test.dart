import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelhues_mapp/features/orders/live_events.dart';
import 'package:travelhues_mapp/features/orders/orders_repository.dart';

/// Over a real connection: events come one by one while the answer is still
/// open, and leaving hangs up.
void main() {
  late HttpServer server;
  late OrdersRepository orders;
  late Future<HttpRequest> asked;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    asked = server.first;
    orders = OrdersRepository(
      Dio(BaseOptions(baseUrl: 'http://127.0.0.1:${server.port}')),
    );
  });
  tearDown(() => server.close(force: true));

  Future<HttpResponse> answer() async {
    final request = await asked;
    expect(request.uri.path, '/me/orders/live');
    expect(request.headers.value('accept'), 'text/event-stream');
    return request.response
      ..bufferOutput = false
      ..headers.contentType = ContentType('text', 'event-stream');
  }

  test('events arrive while the line stays open', () async {
    final got = StreamIterator<LiveEvent>(orders.live());
    final first = got.moveNext();
    final out = await answer();
    out.write('event: hello\ndata: {}\n\n');
    expect(await first, isTrue);
    expect(got.current.type, 'hello');
    final second = got.moveNext();
    out.write('event: typing\ndata: {"orderId":"o1"}\n\n');
    expect(await second, isTrue);
    expect(got.current.data, {'orderId': 'o1'});
    // The server lets go: the end is noticed.
    final end = got.moveNext();
    await out.close();
    expect(await end, isFalse);
  }, timeout: const Timeout(Duration(seconds: 10)));

  test('leaving hangs up', () async {
    final hello = Completer<void>();
    final line = orders.live().listen((_) => hello.complete());
    final out = await answer();
    out.write('event: hello\ndata: {}\n\n');
    await hello.future;
    unawaited(line.cancel());
    // Writing on fails or ends once the other side is gone.
    var open = true;
    unawaited(out.done.then((_) => open = false, onError: (_) => open = false));
    for (var i = 0; open && i < 60; i++) {
      try {
        out.write(': still there\n\n');
      } catch (_) {
        open = false;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(open, isFalse);
  }, timeout: const Timeout(Duration(seconds: 10)));

  test('a server that does not know it yet is an error, not a hang', () async {
    unawaited(
      asked.then((r) {
        r.response.statusCode = 404;
        return r.response.close();
      }),
    );
    await expectLater(orders.live(), emitsError(isA<DioException>()));
  });
}
