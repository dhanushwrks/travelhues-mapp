import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../shared/models/story.dart';

final studioRepositoryProvider = Provider<StudioRepository>((ref) {
  return StudioRepository(ref.watch(dioProvider));
});

/// A find category and the kinds that belong to it.
class SpotCatalogItem {
  const SpotCatalogItem({required this.slug, required this.label, required this.kinds});

  final String slug;
  final String label;
  final List<String> kinds;

  factory SpotCatalogItem.fromJson(Map<String, dynamic> json) => SpotCatalogItem(
        slug: json['slug'] as String? ?? '',
        label: json['label'] as String? ?? '',
        kinds: (json['kinds'] as List?)?.map((e) => '$e').toList() ?? const [],
      );
}

const seedSpotCatalog = [
  SpotCatalogItem(slug: 'stay', label: 'Stay', kinds: ['Hotel', 'Guesthouse', 'Homestay']),
  SpotCatalogItem(slug: 'food', label: 'Food', kinds: ['Restaurant', 'Cafe', 'Street food']),
  SpotCatalogItem(slug: 'activity', label: 'Activity', kinds: ['Trek', 'Class', 'Boat', 'Walk']),
  SpotCatalogItem(
    slug: 'sightseeing',
    label: 'Sightseeing',
    kinds: ['Temple', 'Viewpoint', 'Neighborhood'],
  ),
  SpotCatalogItem(slug: 'shop', label: 'Shop', kinds: ['Market', 'Boutique']),
  SpotCatalogItem(slug: 'rental', label: 'Rental', kinds: ['Car', 'Bike', 'Scooter']),
];

/// Writes for stories, finds, plans, blogs and shorts, plus media upload.
class StudioRepository {
  StudioRepository(this._dio);

  final Dio _dio;

  static var _lastStamp = 0;

  /// Same id format as the web desk: a readable slug plus a time suffix.
  /// The suffix only moves forward, so two slugs made in the same
  /// millisecond still differ.
  static String slugify(String title, String prefix) {
    var base = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (base.length > 40) base = base.substring(0, 40).replaceAll(RegExp(r'-+$'), '');
    if (base.isEmpty) base = prefix;
    final now = DateTime.now().millisecondsSinceEpoch;
    _lastStamp = now > _lastStamp ? now : _lastStamp + 1;
    return '$base-${_lastStamp.toRadixString(36)}';
  }

  /// Uploads a `data:` URL and returns an absolute URL. Web addresses pass
  /// through untouched, so already-saved pictures are not re-uploaded.
  Future<String> upload(String value) async {
    if (value.isEmpty) return '';
    if (!value.startsWith('data:')) return mediaUrl(value);
    final response = await _dio.post<Map<String, dynamic>>(
      '/media',
      data: {'dataUrl': value},
      options: Options(
        sendTimeout: const Duration(minutes: 3),
        receiveTimeout: const Duration(minutes: 3),
      ),
    );
    return mediaUrl(response.data?['url'] as String? ?? '');
  }

  /// Uploads several pictures a few at a time, keeping their order.
  Future<List<String>> uploadAll(List<String> values) async {
    final out = List<String>.filled(values.length, '');
    var next = 0;
    Future<void> worker() async {
      while (true) {
        final index = next++;
        if (index >= values.length) return;
        out[index] = await upload(values[index]);
      }
    }

    await Future.wait(List.generate(math.min(3, values.length), (_) => worker()));
    return out;
  }

  Future<List<SpotCatalogItem>> loadCatalog() async {
    try {
      final response = await _dio.get<List<dynamic>>('/spot-catalog');
      final items = (response.data ?? const [])
          .whereType<Map>()
          .map((e) => SpotCatalogItem.fromJson(e.cast<String, dynamic>()))
          .where((e) => e.slug.isNotEmpty)
          .toList();
      return items.isEmpty ? seedSpotCatalog : items;
    } catch (_) {
      return seedSpotCatalog;
    }
  }

  // ── Stories ─────────────────────────────────────────────────────────────

  Future<Story> createStory(Map<String, dynamic> body) async {
    final response = await _dio.post<Map<String, dynamic>>('/stories', data: body);
    return Story.fromJson(response.data ?? const {});
  }

  Future<void> updateStory(String slug, Map<String, dynamic> body) async {
    await _dio.put<dynamic>('/stories/$slug', data: body);
  }

  // ── Finds ───────────────────────────────────────────────────────────────

  Future<void> createSpot(String story, Map<String, dynamic> body) async {
    await _dio.post<dynamic>('/stories/$story/spots', data: body);
  }

  Future<void> updateSpot(String story, String id, Map<String, dynamic> body) async {
    await _dio.put<dynamic>('/stories/$story/spots/$id', data: body);
  }

  // ── Blogs ───────────────────────────────────────────────────────────────

  Future<void> createBlog(String story, Map<String, dynamic> body) async {
    await _dio.post<dynamic>('/stories/$story/blogs', data: body);
  }

  Future<void> updateBlog(String story, String slug, Map<String, dynamic> body) async {
    await _dio.put<dynamic>('/stories/$story/blogs/$slug', data: body);
  }

  // ── Plans ───────────────────────────────────────────────────────────────

  Future<void> createItinerary(String story, Map<String, dynamic> body) async {
    await _dio.post<dynamic>('/stories/$story/itineraries', data: body);
  }

  Future<void> updateItinerary(String story, String slug, Map<String, dynamic> body) async {
    await _dio.put<dynamic>('/stories/$story/itineraries/$slug', data: body);
  }

  /// `kind`: story | spots | itineraries | blogs.
  Future<void> setArchived(String story, String kind, String id, bool archived) async {
    final path = kind == 'story' ? '/stories/$story/archive' : '/stories/$story/$kind/$id/archive';
    await _dio.post<dynamic>(path, data: {'archived': archived});
  }

  // ── Shorts ──────────────────────────────────────────────────────────────

  Future<void> createGlimpse(Map<String, dynamic> body) async {
    await _dio.post<dynamic>('/glimpses', data: body);
  }

  /// Removes a short the signed-in creator posted.
  Future<void> deleteGlimpse(String id) async {
    await _dio.delete<dynamic>('/glimpses/${Uri.encodeComponent(id)}');
  }

  // ── Purchases ───────────────────────────────────────────────────────────

  /// `kind`: spot | itinerary | blog.
  Future<void> purchase({
    required String storySlug,
    required String kind,
    required String itemId,
  }) async {
    await _dio.post<dynamic>(
      '/purchases',
      data: {'storySlug': storySlug, 'kind': kind, 'itemId': itemId},
    );
  }
}
