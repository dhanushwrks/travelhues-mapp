import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';

String _s(Object? v) => v is String ? v : '';

/// One line in the inbox behind the bell.
class AppNotice {
  const AppNotice({
    required this.id,
    this.kind = '',
    this.topic = '',
    this.title = '',
    this.body = '',
    this.go = '',
    this.byName = '',
    this.byImage = '',
    this.read = false,
    this.at,
  });

  factory AppNotice.fromJson(Map<String, dynamic> json) {
    final by = json['by'];
    return AppNotice(
      id: _s(json['id']),
      kind: _s(json['kind']),
      topic: _s(json['topic']),
      title: _s(json['title']),
      body: _s(json['body']),
      go: _s(json['go']),
      byName: by is Map ? _s(by['name']) : '',
      byImage: by is Map ? _s(by['avatarUrl']) : '',
      read: json['read'] == true,
      at: DateTime.tryParse(_s(json['at']))?.toLocal(),
    );
  }

  final String id;
  final String kind;

  /// What it is about, like `trip:<id>`. Opening that reads it.
  final String topic;
  final String title;
  final String body;

  /// The page it opens. Empty when this app has no such page.
  final String go;
  final String byName;
  final String byImage;
  final bool read;
  final DateTime? at;

  /// A newer server may name a page this app does not have yet.
  String get page => _pages.hasMatch(go) ? go : '';

  AppNotice asRead() => AppNotice(
    id: id,
    kind: kind,
    topic: topic,
    title: title,
    body: body,
    go: go,
    byName: byName,
    byImage: byImage,
    read: true,
    at: at,
  );
}

final _pages = RegExp(
  r'^(/trips|/creator/earn|/(trips/plan|orders|found|t|account/reels|creator/trips)/[\w-]+(\?tab=\w+)?)$',
);

class AppInbox {
  const AppInbox([this.items = const []]);

  factory AppInbox.fromJson(Object? json) => AppInbox([
    if (json is Map && json['items'] is List)
      for (final row in json['items'] as List)
        if (row is Map) AppNotice.fromJson(row.cast<String, dynamic>()),
  ]);

  final List<AppNotice> items;
  int get unread => items.where((n) => !n.read).length;

  AppInbox reading(bool Function(AppNotice n) match) =>
      AppInbox([for (final n in items) !n.read && match(n) ? n.asRead() : n]);
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => NotificationsRepository(ref.watch(dioProvider)),
);

class NotificationsRepository {
  NotificationsRepository(this._dio);
  final Dio _dio;

  /// Empty while the server does not know about it.
  Future<AppInbox> inbox() async {
    try {
      return AppInbox.fromJson(
        (await _dio.get<dynamic>('/me/notifications')).data,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return const AppInbox();
      rethrow;
    }
  }

  /// One of `all`, `id` and `topic`.
  Future<AppInbox> read(Map<String, Object> what) async => AppInbox.fromJson(
    (await _dio.post<dynamic>('/me/notifications/read', data: what)).data,
  );
}

final inboxProvider =
    AsyncNotifierProvider.autoDispose<InboxNotifier, AppInbox>(
      InboxNotifier.new,
      retry: (_, _) => null,
    );

/// The inbox. Looks again when they come back to the app, and every two
/// minutes while it is open.
class InboxNotifier extends AsyncNotifier<AppInbox> {
  NotificationsRepository get _repo =>
      ref.read(notificationsRepositoryProvider);

  @override
  Future<AppInbox> build() async {
    if (ref.watch(sessionProvider).value == null) return const AppInbox();
    var awake = true;
    final app = AppLifecycleListener(
      onHide: () => awake = false,
      onResume: () {
        awake = true;
        refresh();
      },
    );
    final again = Timer.periodic(const Duration(minutes: 2), (_) {
      if (awake) refresh();
    });
    ref.onDispose(app.dispose);
    ref.onDispose(again.cancel);
    return _repo.inbox();
  }

  /// Quiet: what is on the page stays when it does not load.
  Future<void> refresh() => _keep(_repo.inbox);

  Future<void> readAll() => _read({'all': true}, (_) => true);

  Future<void> readOne(String id) => _read({'id': id}, (n) => n.id == id);

  /// They opened what it is about. [live]: they are looking at it now, so
  /// something may have come in since the inbox was last loaded.
  Future<void> seen(String topic, {bool live = false}) async {
    // Opened from a link, the app may still be signing them in.
    if (await ref.read(sessionProvider.future) == null || !ref.mounted) return;
    final now = state.value;
    final has =
        now == null || now.items.any((n) => !n.read && n.topic == topic);
    if (!live && !has) return;
    await _read({'topic': topic}, (n) => n.topic == topic);
  }

  Future<void> _read(
    Map<String, Object> what,
    bool Function(AppNotice n) match,
  ) async {
    final now = state.value;
    if (now != null) state = AsyncData(now.reading(match));
    await _keep(() => _repo.read(what));
  }

  Future<void> _keep(Future<AppInbox> Function() call) async {
    try {
      final next = await call();
      if (ref.mounted) state = AsyncData(next);
    } catch (_) {
      // The next look tries again.
    }
  }
}

/// Reads what the inbox says about [topic] when the page opens.
class Seen extends ConsumerStatefulWidget {
  const Seen({super.key, required this.topic, required this.child});
  final String topic;
  final Widget child;

  @override
  ConsumerState<Seen> createState() => _SeenState();
}

class _SeenState extends ConsumerState<Seen> {
  @override
  void initState() {
    super.initState();
    // Held while the page is open, so it is not let go halfway.
    ref.listenManual(inboxProvider, (_, _) {});
    Future.microtask(() {
      if (mounted) ref.read(inboxProvider.notifier).seen(widget.topic);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
