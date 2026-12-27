import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session_controller.dart';
import '../../shared/content_repository.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/person.dart';
import '../creator_studio/service_forms.dart';
import '../creator_studio/studio_api.dart';
import 'book_sheets.dart';

/// `/orders/ask`: who takes a Priority DM, at what price, and the way to send
/// one. A search also finds the others, and says they take no questions.
class AskCreatorScreen extends ConsumerStatefulWidget {
  const AskCreatorScreen({super.key});

  @override
  ConsumerState<AskCreatorScreen> createState() => _AskCreatorScreenState();
}

class _AskCreatorScreenState extends ConsumerState<AskCreatorScreen> {
  final _search = TextEditingController();
  Timer? _wait;
  String _q = '';
  List<CreatorListItem> _items = const [];
  CreatorsPage? _page;
  Object? _error;
  bool _busy = true;

  /// Which load is the newest; an older answer is dropped.
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final turn = ++_turn;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final page = await ref
          .read(contentRepositoryProvider)
          .loadCreators(
            q: _q,
            ask: 'dm',
            page: more ? (_page?.page ?? 0) + 1 : 1,
            limit: 24,
          );
      if (!mounted || turn != _turn) return;
      setState(() {
        _items = [if (more) ..._items, ...page.items];
        _page = page;
        _busy = false;
      });
    } catch (e) {
      if (!mounted || turn != _turn) return;
      setState(() {
        _error = e;
        _busy = false;
      });
    }
  }

  void _find(String text) {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 300), () {
      _q = text.trim();
      _load();
    });
  }

  void _clear() {
    _wait?.cancel();
    _search.clear();
    _q = '';
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).value?.username ?? '';
    final others = _items.where((c) => c.username != me);
    final open = [...others.where((c) => c.dm != null)];
    // Only for who looks for somebody; otherwise they are in the way.
    final closed = _q.isEmpty
        ? const <CreatorListItem>[]
        : [...others.where((c) => c.dm == null)];
    final page = _page;
    // Those who take questions come first, so past them there is no more.
    final more =
        page != null &&
        page.hasMore &&
        (_q.isNotEmpty || (_items.isNotEmpty && _items.last.dm != null));
    return HuePage(
      back: true,
      title: 'Ask a creator',
      sub: 'A Priority DM to someone who has been there',
      onRefresh: _load,
      children: [
        TextField(
          key: const ValueKey('ask-search'),
          controller: _search,
          onChanged: _find,
          textInputAction: TextInputAction.search,
          style: Hue.body(15),
          decoration: hueInput(
            'Search by name',
          ).copyWith(prefixIcon: Icon(Icons.search_rounded, color: Hue.link)),
        ),
        if (page != null && !page.paymentsOpen && open.isNotEmpty)
          HueCard(
            color: Hue.blush,
            child: Text(
              'Sending opens soon. We are still setting up payments.',
              style: Hue.body(13, height: 1.4),
            ),
          ),
        if (_error != null)
          HueError(error: _error!, onRetry: _load)
        else if (_busy && _items.isEmpty)
          const HueLoading(height: 240)
        else ...[
          for (final c in open)
            _AskCard(creator: c, paymentsOpen: page?.paymentsOpen ?? false),
          for (final c in closed) _ClosedRow(creator: c),
          if (open.isEmpty && !_busy)
            _q.isEmpty
                ? const HueEmpty(
                    title: 'Nobody takes questions yet',
                    sub: 'Creators switch this on themselves. Their trips are still there to plan from.',
                    art: 'hero',
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (closed.isEmpty) ...[
                        Text(
                          'No creator called "$_q".',
                          style: Hue.body(14, color: Hue.muted),
                        ),
                        const SizedBox(height: 12),
                      ],
                      HueButton(
                        'See who takes questions',
                        secondary: true,
                        onPressed: _clear,
                      ),
                    ],
                  ),
          if (more)
            HueButton(
              'Show more',
              secondary: true,
              busy: _busy,
              onPressed: () => _load(more: true),
            ),
        ],
      ],
    );
  }
}

class _Who extends StatelessWidget {
  const _Who({required this.creator, required this.line});
  final CreatorListItem creator;
  final String line;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      HueAvatar(name: creator.displayName, image: creator.avatarUrl, size: 48),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              creator.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Hue.body(16, weight: FontWeight.w700),
            ),
            if (line.isNotEmpty)
              Text(
                line,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(13, color: Hue.muted, height: 1.35),
              ),
          ],
        ),
      ),
      const SizedBox(width: 8),
      Icon(Icons.chevron_right_rounded, color: Hue.muted),
    ],
  );
}

class _AskCard extends ConsumerWidget {
  const _AskCard({required this.creator, required this.paymentsOpen});
  final CreatorListItem creator;
  final bool paymentsOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dm = creator.dm!;
    return HueCard(
      onTap: () => context.push('/u/${creator.username}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Who(creator: creator, line: creator.blurb),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatInr(dm.d('priceInr')),
                      style: Hue.body(16, weight: FontWeight.w800),
                    ),
                    Text(
                      'Answer ${withinLabel(dm.i('slaHours'))}',
                      style: Hue.body(12, color: Hue.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              HueButton(
                'Priority DM',
                icon: Icons.forum_outlined,
                expand: false,
                onPressed: () => showBookSheet(
                  context,
                  ref,
                  username: creator.username,
                  name: creator.displayName,
                  service: dm,
                  paymentsOpen: paymentsOpen,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ClosedRow extends StatelessWidget {
  const _ClosedRow({required this.creator});
  final CreatorListItem creator;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.all(12),
    onTap: () => context.push('/u/${creator.username}'),
    child: _Who(creator: creator, line: 'Takes no questions right now'),
  );
}
