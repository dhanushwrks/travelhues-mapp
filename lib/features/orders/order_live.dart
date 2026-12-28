import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/session_controller.dart';
import '../creator_studio/studio_api.dart';
import '../notifications/notifications.dart';
import 'live_events.dart';
import 'orders_repository.dart';

/// Watched by every page that shows orders: while one is open, messages and
/// changes arrive by themselves. True while the line is up.
final orderLiveProvider = NotifierProvider.autoDispose<OrderLive, bool>(
  OrderLive.new,
);

class OrderLive extends Notifier<bool> {
  StreamSubscription<LiveEvent>? _line;
  Timer? _again;
  Timer? _bell;
  int _failed = 0;
  bool _away = false;

  @override
  bool build() {
    // Built again once they are signed in, after being let go before.
    _away = false;
    _failed = 0;
    // A renewed sign-in does not need a new line, another person does.
    final who = ref.watch(sessionProvider.select((s) => s.value?.username));
    final app = AppLifecycleListener(
      onHide: () {
        _away = true;
        _close();
      },
      onShow: () {
        _away = false;
        _failed = 0;
        _open();
      },
    );
    ref.onDispose(() {
      app.dispose();
      _away = true;
      _close();
      _bell?.cancel();
    });
    if (who != null) Future.microtask(_open);
    return false;
  }

  void _close() {
    _again?.cancel();
    _line?.cancel();
    _line = null;
  }

  void _open() {
    if (_away || !ref.mounted) return;
    _close();
    _line = ref
        .read(ordersRepositoryProvider)
        .live()
        .listen(
          _on,
          onError: (Object _) => _lost(),
          onDone: _lost,
          cancelOnError: true,
        );
  }

  /// Tries again after 1, 2, 4 ... 30 seconds. Until then the pages still move,
  /// by asking each time.
  void _lost() {
    if (_away || !ref.mounted) return;
    _line = null;
    state = false;
    if (_failed > 0) _reload();
    final wait = Duration(seconds: _failed > 4 ? 30 : 1 << _failed);
    _failed++;
    _again?.cancel();
    _again = Timer(wait, _open);
  }

  void _on(LiveEvent event) {
    if (!ref.mounted) return;
    switch (event.type) {
      case 'hello':
        _failed = 0;
        state = true;
        // What happened before the line was up.
        _reload();
      case 'message':
        final message = event.data.m('message');
        final id = message.s('orderId');
        _order(event.data.m('order'));
        if (ref.exists(orderMessagesProvider(id))) {
          ref.read(orderMessagesProvider(id).notifier).put(message);
        }
        ref.read(orderTypingProvider(id).notifier).stop();
        _ring();
      case 'order':
        _order(event.data.m('order'));
        _ring();
      case 'typing':
        ref.read(orderTypingProvider(event.data.s('orderId')).notifier).start();
    }
  }

  void _order(Json order) {
    final id = order.s('id');
    if (id.isEmpty) return;
    if (ref.exists(orderProvider(id))) {
      ref.read(orderProvider(id).notifier).put(order);
    }
    final list = order.s('role') == 'creator'
        ? creatorOrdersProvider
        : myOrdersProvider;
    if (ref.exists(list)) ref.read(list.notifier).put(order);
  }

  void _reload() {
    ref.invalidate(orderProvider);
    ref.invalidate(orderMessagesProvider);
    ref.invalidate(myOrdersProvider);
    ref.invalidate(creatorOrdersProvider);
  }

  /// The bell hears of it a moment later than this line does.
  void _ring() {
    _bell?.cancel();
    _bell = Timer(const Duration(seconds: 1), () {
      if (ref.mounted && ref.exists(inboxProvider)) {
        ref.read(inboxProvider.notifier).refresh();
      }
    });
  }
}

/// Whether the other one is writing right now.
final orderTypingProvider = NotifierProvider.family<OrderTyping, bool, String>(
  OrderTyping.new,
);

class OrderTyping extends Notifier<bool> {
  OrderTyping(this.id);
  final String id;
  Timer? _end;

  @override
  bool build() {
    ref.onDispose(() => _end?.cancel());
    return false;
  }

  void start() {
    state = true;
    _end?.cancel();
    _end = Timer(const Duration(seconds: 6), () => state = false);
  }

  void stop() {
    _end?.cancel();
    state = false;
  }
}

/// A message on its way. It stays here, with its words, until it is there.
class Outgoing {
  const Outgoing(this.id, this.body, this.at, {this.failed = false});
  final String id;
  final String body;
  final DateTime at;
  final bool failed;
}

final orderOutboxProvider =
    NotifierProvider.family<OrderOutbox, List<Outgoing>, String>(
      OrderOutbox.new,
    );

class OrderOutbox extends Notifier<List<Outgoing>> {
  OrderOutbox(this.orderId);
  final String orderId;

  /// One after the other, so they arrive in the order they were written.
  Future<void> _queue = Future.value();

  @override
  List<Outgoing> build() {
    // Never sent as somebody else.
    ref.watch(sessionProvider.select((s) => s.value?.username));
    return const [];
  }

  Future<void> send(String body) =>
      _send(Outgoing(const Uuid().v4(), body, DateTime.now()));

  Future<void> retry(Outgoing message) =>
      _send(Outgoing(message.id, message.body, DateTime.now()));

  void drop(Outgoing message) =>
      state = state.where((m) => m.id != message.id).toList();

  Future<void> _send(Outgoing message) {
    state = [...state.where((m) => m.id != message.id), message];
    return _queue = _queue.then((_) async {
      if (!ref.mounted || !state.any((m) => m.id == message.id)) return;
      try {
        final saved = await ref
            .read(ordersRepositoryProvider)
            .send(orderId, message.body, messageId: message.id);
        if (!ref.mounted) return;
        if (ref.exists(orderMessagesProvider(orderId))) {
          ref.read(orderMessagesProvider(orderId).notifier).put(saved);
        }
        drop(message);
        // A first answer changes the order too. Live, it is here already.
        if (!(ref.exists(orderLiveProvider) && ref.read(orderLiveProvider))) {
          ref.invalidate(orderProvider(orderId));
          ref.invalidate(myOrdersProvider);
          ref.invalidate(creatorOrdersProvider);
        }
      } catch (_) {
        if (!ref.mounted) return;
        state = [
          for (final m in state)
            m.id == message.id ? Outgoing(m.id, m.body, m.at, failed: true) : m,
        ];
      }
    });
  }
}
