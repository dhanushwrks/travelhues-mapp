import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';

/// The link of a reel or short video in what another app shared; empty when
/// there is none. A long text is an email, whatever links it ends with.
String reelLink(String text) {
  if (text.trim().length > 400) return '';
  for (final m in RegExp(r'https?://[^\s<>"]+').allMatches(text)) {
    final uri = Uri.tryParse(m.group(0)!);
    final host = (uri?.host ?? '').toLowerCase().replaceFirst(
      RegExp(r'^(www|m|vm|vt)\.'),
      '',
    );
    final path = uri?.path ?? '';
    final reel = switch (host) {
      'instagram.com' => RegExp(r'/(reels?|p|tv)/[\w-]+').hasMatch(path),
      'youtube.com' =>
        path.startsWith('/shorts/') || uri!.queryParameters.containsKey('v'),
      'youtu.be' => path.length > 6,
      'tiktok.com' => path.length > 1,
      'x.com' || 'twitter.com' => path.contains('/status/'),
      _ => false,
    };
    if (reel) return m.group(0)!;
  }
  return '';
}

String _s(Object? v) => v is String ? v : '';
int _i(Object? v) => v is num ? v.toInt() : 0;
List<Map<String, dynamic>> _maps(Object? v) => [
  if (v is List)
    for (final m in v)
      if (m is Map) m.cast<String, dynamic>(),
];

/// A place on Google Maps.
class ReelMatch {
  const ReelMatch({
    required this.placeId,
    required this.name,
    this.address = '',
    this.lat,
    this.lng,
    this.rating,
    this.mapsUrl = '',
  });
  final String placeId;
  final String name;
  final String address;
  final double? lat;
  final double? lng;
  final double? rating;
  final String mapsUrl;

  factory ReelMatch.fromJson(Map<String, dynamic> m) => ReelMatch(
    placeId: _s(m['placeId'] ?? m['googlePlaceId']),
    name: _s(m['name']),
    address: _s(m['address']),
    lat: (m['lat'] as num?)?.toDouble(),
    lng: (m['lng'] as num?)?.toDouble(),
    rating: (m['rating'] as num?)?.toDouble(),
    mapsUrl: _s(m['mapsUrl']),
  );
}

/// One place a reel talks about, and what it may be on the map.
class ReelPlace {
  const ReelPlace({
    required this.key,
    required this.name,
    required this.category,
    this.tip = '',
    this.match,
    this.options = const [],
    this.savedPlaceId = '',
  });
  final String key;
  final String name;
  final String category;
  final String tip;

  /// Set when it is clearly this place; otherwise the person picks.
  final ReelMatch? match;
  final List<ReelMatch> options;
  final String savedPlaceId;

  factory ReelPlace.fromJson(Map<String, dynamic> m) => ReelPlace(
    key: _s(m['key']),
    name: _s(m['name']),
    category: _s(m['category']),
    tip: _s(m['tip']),
    match: m['match'] is Map
        ? ReelMatch.fromJson((m['match'] as Map).cast<String, dynamic>())
        : null,
    options: _maps(m['options']).map(ReelMatch.fromJson).toList(),
    savedPlaceId: _s(m['savedPlaceId']),
  );
}

/// What an item of a trip is called for a place of this [category].
String reelItemKind(String category) => switch (category) {
  'stay' => 'Stay',
  'food' => 'Food',
  'activity' => 'Activity',
  _ => 'Sight',
};

class Reel {
  const Reel({
    required this.id,
    required this.status,
    required this.url,
    this.platform = '',
    this.author = '',
    this.thumbnail = '',
    this.caption = '',
    this.country = '',
    this.destination = '',
    this.summary = '',
    this.error = '',
    this.stage = '',
    this.percent = 0,
    this.found = 0,
    this.kept = 0,
    this.canRetry = false,
    this.days = const [],
  });
  final String id;

  /// processing, review, saved or failed.
  final String status;
  final String url;
  final String platform;
  final String author;
  final String thumbnail;
  final String caption;

  /// Our name for it: "Korea". Empty when the reel names none, or not yet.
  final String country;
  final String destination;
  final String summary;
  final String error;
  final String stage;
  final int percent;

  /// Places in it, and how many of them are saved.
  final int found;
  final int kept;
  final bool canRetry;
  final List<({int day, String title, List<ReelPlace> places})> days;

  bool get reading => status == 'processing';
  String get where => switch (platform) {
    'instagram' => 'Instagram',
    'youtube' => 'YouTube',
    'tiktok' => 'TikTok',
    'x' => 'X',
    _ => 'Link',
  };

  factory Reel.fromJson(Map<String, dynamic> m) {
    final progress = m['progress'] is Map ? m['progress'] as Map : const {};
    return Reel(
      id: _s(m['id']),
      status: _s(m['status']),
      url: _s(m['url']),
      platform: _s(m['platform']),
      author: _s(m['authorHandle']),
      thumbnail: _s(m['thumbnailUrl']),
      caption: _s(m['caption']),
      country: _s(m['countryName']),
      destination: _s(m['destination']),
      summary: _s(m['summary']),
      error: _s(m['error']),
      stage: _s(progress['stage']),
      percent: _i(progress['percent']),
      found: _i(m['found']),
      kept: _i(m['kept']),
      canRetry: m['canRetry'] == true,
      days: [
        for (final d in _maps(m['days']))
          (
            day: _i(d['day']),
            title: _s(d['title']),
            places: _maps(d['places']).map(ReelPlace.fromJson).toList(),
          ),
      ],
    );
  }
}

/// A place kept for later, from a card in the app or from a reel.
class KeptPlace {
  const KeptPlace({
    required this.id,
    required this.category,
    required this.place,
    this.city = '',
    this.country = '',
    this.reelId = '',
  });
  final String id;
  final String category;
  final ReelMatch place;
  final String city;

  /// Our name for it: "Korea".
  final String country;

  /// Empty when it was not a reel.
  final String reelId;

  factory KeptPlace.fromJson(Map<String, dynamic> m) => KeptPlace(
    id: _s(m['id']),
    category: _s(m['category']),
    place: ReelMatch.fromJson(m),
    city: _s(m['city']),
    country: _s(m['countryName']),
    reelId: _s(m['savedReelId']),
  );
}

final reelsRepositoryProvider = Provider<ReelsRepository>(
  (ref) => ReelsRepository(ref.watch(dioProvider)),
);

/// Every reel this person kept, newest first.
final myReelsProvider = FutureProvider.autoDispose<List<Reel>>((ref) async {
  if (ref.watch(sessionProvider).value == null) return const [];
  return ref.watch(reelsRepositoryProvider).mine();
});

class ReelsRepository {
  ReelsRepository(this._dio);
  final Dio _dio;

  Reel _one(Response<dynamic> r) =>
      Reel.fromJson((r.data as Map).cast<String, dynamic>());

  /// Keeps the reel. Sharing one again gives the one already kept.
  Future<Reel> add(String url) async =>
      _one(await _dio.post<dynamic>('/me/reels', data: {'url': url}));

  Future<Reel> one(String id) async =>
      _one(await _dio.get<dynamic>('/me/reels/$id'));

  Future<List<Reel>> mine() async =>
      _maps((await _dio.get<dynamic>('/me/reels')).data)
          .map(Reel.fromJson)
          .toList();

  Future<List<KeptPlace>> places() async =>
      _maps((await _dio.get<dynamic>('/me/saved/places')).data)
          .map(KeptPlace.fromJson)
          .toList();

  /// Keeps any place. One already kept comes back as it is.
  Future<KeptPlace> savePlace(Map<String, dynamic> wish) async =>
      KeptPlace.fromJson(
        ((await _dio.post<dynamic>('/me/saved/places', data: wish)).data as Map)
            .cast<String, dynamic>(),
      );

  /// [picks]: which Google place each key of the reel is.
  Future<Reel> keep(String id, Map<String, String> picks) async => _one(
    await _dio.post<dynamic>(
      '/me/reels/$id/save',
      data: {
        'places': [
          for (final e in picks.entries) {'key': e.key, 'placeId': e.value},
        ],
      },
    ),
  );

  Future<void> remove(String id) => _dio.delete<dynamic>('/me/reels/$id');
  Future<void> removePlace(String id) =>
      _dio.delete<dynamic>('/me/saved/places/$id');
}
