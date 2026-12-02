import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../shared/content_repository.dart';
import '../../shared/models/search.dart';
import '../../shared/widgets/motion.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initialQuery = ''});

  final String initialQuery;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final TextEditingController _query;
  Timer? _debounce;
  var _debounced = '';
  var _loading = true;
  var _loadingMore = false;
  var _error = '';
  var _page = 1;
  var _hasMore = false;
  var _total = 0;
  final _items = <SearchHit>[];

  @override
  void initState() {
    super.initState();
    _query = TextEditingController(text: widget.initialQuery);
    _debounced = widget.initialQuery.trim();
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      setState(() => _debounced = value.trim());
      _reload();
    });
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = '';
      _items.clear();
      _hasMore = false;
    });
    try {
      final page = await ref.read(contentRepositoryProvider).search(
            q: _debounced,
            page: 1,
          );
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page.items.where((h) => h.kind != 'country'));
        _page = 1;
        _hasMore = page.hasMore;
        _total = page.total;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(e, 'Search is not available yet');
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final next = _page + 1;
      final page = await ref.read(contentRepositoryProvider).search(
            q: _debounced,
            page: next,
          );
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items.where((h) => h.kind != 'country'));
        _page = next;
        _hasMore = page.hasMore;
        _total = page.total;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  void _openHit(SearchHit hit) {
    if (hit.kind == 'creator') {
      if (hit.username.isNotEmpty) context.push('/u/${hit.username}');
      return;
    }
    if (hit.storySlug.isNotEmpty) {
      final creator = hit.username.isNotEmpty ? hit.username : 'story';
      context.push('/stories/$creator/${hit.storySlug}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Search')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: TextField(
              controller: _query,
              decoration: const InputDecoration(
                hintText: 'Stories, finds, itineraries',
                prefixIcon: Icon(Icons.search),
              ),
              textInputAction: TextInputAction.search,
              onChanged: _onQueryChanged,
              onSubmitted: (v) {
                setState(() => _debounced = v.trim());
                _reload();
              },
            ),
          ),
          if (_total > 0 && !_loading)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '$_total results',
                style: const TextStyle(color: ThColors.muted, fontSize: 13),
              ),
            ),
          Expanded(
            child: _loading
                ? const ThLoading()
                : _error.isNotEmpty
                    ? Center(child: Text(_error))
                    : _items.isEmpty
                        ? const Center(
                            child: Text(
                              'No matches yet.',
                              style: TextStyle(color: ThColors.muted),
                            ),
                          )
                        : NotificationListener<ScrollNotification>(
                            onNotification: (n) {
                              if (n.metrics.pixels >
                                  n.metrics.maxScrollExtent - 240) {
                                _loadMore();
                              }
                              return false;
                            },
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                              itemCount: _items.length + (_loadingMore ? 1 : 0),
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                if (index >= _items.length) {
                                  return const Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                  );
                                }
                                final hit = _items[index];
                                return ListTile(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    side: const BorderSide(color: ThColors.border),
                                  ),
                                  tileColor: ThColors.card,
                                  leading: ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: SizedBox(
                                      width: 52,
                                      height: 52,
                                      child: hit.imageUrl.isEmpty
                                          ? Container(color: ThColors.border)
                                          : CachedNetworkImage(
                                              imageUrl: mediaUrl(hit.imageUrl),
                                              fit: BoxFit.cover,
                                              errorWidget: (_, _, _) =>
                                                  Container(color: ThColors.border),
                                            ),
                                    ),
                                  ),
                                  title: Text(
                                    hit.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    [
                                      hit.kind,
                                      if (hit.subtitle.isNotEmpty) hit.subtitle,
                                    ].join(' · '),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onTap: () => _openHit(hit),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
