import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import 'models/glimpse.dart';
import 'models/itinerary.dart';
import 'models/listing.dart';
import 'models/person.dart';
import 'models/search.dart';
import 'models/short_ad.dart';
import 'models/story.dart';

final contentRepositoryProvider = Provider<ContentRepository>((ref) {
  return ContentRepository(ref.watch(dioProvider));
});

class ContentRepository {
  ContentRepository(this._dio);

  final Dio _dio;

  /// Published affiliate stays and activities close to a point. Failures return
  /// an empty set so a spot sheet never breaks because of recommendations.
  Future<NearbyListings> loadNearbyListings({
    required double lat,
    required double lng,
    List<String> tags = const [],
    int limit = 6,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/listings/nearby',
        queryParameters: {
          'lat': lat,
          'lng': lng,
          'limit': limit,
          if (tags.isNotEmpty) 'tags': tags.take(8).join(','),
        },
      );
      final data = response.data;
      return data == null ? const NearbyListings() : NearbyListings.fromJson(data);
    } catch (_) {
      return const NearbyListings();
    }
  }

  Future<void> trackListingImpressions({
    required List<String> listingIds,
    required String spotId,
    required String surface,
  }) async {
    if (listingIds.isEmpty) return;
    try {
      await _dio.post<void>(
        '/listings/events',
        data: {
          'type': 'impression',
          'listingIds': listingIds,
          'spotId': spotId,
          'surface': surface,
        },
      );
    } catch (_) {}
  }

  Future<List<Story>> loadStories() async {
    final response = await _dio.get<List<dynamic>>('/stories');
    return (response.data ?? const [])
        .whereType<Map>()
        .map((e) => Story.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<List<ReadyItinerary>> loadDestinationItineraries({
    required String name,
    required String country,
    required double lat,
    required double lng,
  }) async {
    final response = await _dio.get<List<dynamic>>(
      '/itineraries/by-destination',
      queryParameters: {'name': name, 'country': country, 'lat': lat, 'lng': lng},
    );
    return (response.data ?? const [])
        .whereType<Map>()
        .map((e) => ReadyItinerary.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<List<OwnedPurchase>> loadPurchases() async {
    final response = await _dio.get<List<dynamic>>('/me/purchases');
    return (response.data ?? const [])
        .whereType<Map>()
        .map((e) => OwnedPurchase.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<Story?> loadStory(String slug) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/stories/$slug');
      final data = response.data;
      if (data == null) return null;
      return Story.fromJson(data);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<List<Glimpse>> loadGlimpses({
    String? country,
    String? storySlug,
    int? limit,
  }) async {
    final response = await _dio.get<List<dynamic>>(
      '/glimpses',
      queryParameters: {
        if (country != null && country.isNotEmpty) 'country': country,
        if (storySlug != null && storySlug.isNotEmpty) 'storySlug': storySlug,
        'limit': ?limit,
      },
    );
    return (response.data ?? const [])
        .whereType<Map>()
        .map((e) => Glimpse.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  /// Sponsored slides for the Hues feed, managed from the admin desk.
  /// An empty list means "no ads". The built-in set is only used when the
  /// endpoint cannot be reached (e.g. an API that predates `/ads/hues`).
  Future<List<ShortAd>> loadHuesAds() async {
    try {
      final response = await _dio.get<List<dynamic>>('/ads/hues');
      return (response.data ?? const [])
          .map(ShortAd.tryParse)
          .whereType<ShortAd>()
          .toList();
    } catch (_) {
      return defaultShortAds;
    }
  }

  /// Only ads somebody booked: none when there are none, or no answer.
  Future<List<ShortAd>> publishedAds() async =>
      ((await _dio.get<List<dynamic>>('/ads/hues')).data ?? const [])
          .map(ShortAd.tryParse)
          .whereType<ShortAd>()
          .toList();

  Future<List<CountryItem>> loadEnabledCountries() async {
    final settings = await _dio.get<Map<String, dynamic>>('/settings');
    final countries = await _dio.get<List<dynamic>>('/countries');
    final enabled = ((settings.data?['app'] as Map?)?['enabledCountries'] as List?)
            ?.map((e) => '$e'.toUpperCase())
            .toSet() ??
        {};
    return (countries.data ?? const [])
        .whereType<Map>()
        .map((e) => CountryItem.fromJson(e.cast<String, dynamic>()))
        .where((c) => enabled.isEmpty || enabled.contains(c.code.toUpperCase()))
        .toList();
  }

  Future<List<FlightDeal>> loadFlightDeals({String? origin, int limit = 4}) async {
    final response = await _dio.get<dynamic>(
      '/flight-deals',
      queryParameters: {
        if (origin != null && origin.isNotEmpty) 'origin': origin.toUpperCase(),
        'limit': limit,
        'sort': 'featured',
      },
    );
    final data = response.data;
    final items = data is Map
        ? (data['items'] as List? ?? const [])
        : (data is List ? data : const []);
    return items
        .whereType<Map>()
        .map((e) => FlightDeal.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<Person?> loadMe() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/me');
      final data = response.data;
      if (data == null) return null;
      return Person.fromJson(data);
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) return null;
      rethrow;
    }
  }

  Future<CreatorsPage> loadCreators({
    String q = '',
    String? country,
    int page = 1,
    int limit = 12,
    String ask = '',
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/creators',
      queryParameters: {
        if (q.trim().isNotEmpty) 'q': q.trim(),
        if (country != null && country.isNotEmpty) 'country': country,
        if (ask.isNotEmpty) 'ask': ask,
        'page': page,
        'limit': limit.clamp(1, 24),
      },
    );
    return CreatorsPage.fromJson(response.data ?? const {});
  }

  Future<SearchPage> search({
    String q = '',
    String kind = 'all',
    String country = '',
    String find = '',
    String sort = 'relevance',
    int page = 1,
    int limit = 8,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/search',
      queryParameters: {
        'q': q,
        'kind': kind,
        'country': country,
        'find': find,
        'sort': sort,
        'page': page,
        'limit': limit,
      },
    );
    return SearchPage.fromJson(response.data ?? const {});
  }

  Future<List<Story>> loadDestinations({String? country, int limit = 20}) async {
    final response = await _dio.get<List<dynamic>>(
      '/destinations',
      queryParameters: {
        if (country != null && country.isNotEmpty) 'country': country,
        'limit': limit,
      },
    );
    return (response.data ?? const [])
        .whereType<Map>()
        .map((e) => Story.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<FlightDeal?> loadFlightDeal(String id) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/flight-deals/$id');
      final data = response.data;
      if (data == null) return null;
      return FlightDeal.fromJson(data);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<void> trackFlightDealEvent(String dealId, String type) async {
    try {
      await _dio.post(
        '/flight-deals/$dealId/events',
        data: {'type': type},
      );
    } catch (_) {}
  }

  Future<List<Story>> loadMyStories() async {
    final response = await _dio.get<List<dynamic>>('/me/stories');
    return (response.data ?? const [])
        .whereType<Map>()
        .map((e) => Story.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<({Story story, ItineraryDetail itinerary})?> loadItinerary(
    String storySlug,
    String itinerarySlug,
  ) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/stories/$storySlug/itineraries/$itinerarySlug',
      );
      final data = response.data;
      if (data == null) return null;
      final storyJson = data['story'];
      final itineraryJson = data['itinerary'];
      if (storyJson is! Map || itineraryJson is! Map) return null;
      return (
        story: Story.fromJson(storyJson.cast<String, dynamic>()),
        itinerary: ItineraryDetail.fromJson(itineraryJson.cast<String, dynamic>()),
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }
}

/// A creator itinerary offered while a traveller is starting a trip.
class ReadyItinerary {
  const ReadyItinerary({
    required this.storySlug,
    required this.itinerarySlug,
    required this.title,
    required this.summary,
    required this.coverUrl,
    required this.dayCount,
    required this.priceInr,
    required this.purchaseOnly,
    required this.free,
    required this.owned,
    required this.creatorName,
    required this.match,
  });

  final String storySlug;
  final String itinerarySlug;
  final String title;
  final String summary;
  final String coverUrl;
  final int dayCount;
  final int priceInr;
  final bool purchaseOnly;
  final bool free;
  final bool owned;
  final String creatorName;
  final String match;

  factory ReadyItinerary.fromJson(Map<String, dynamic> json) => ReadyItinerary(
        storySlug: json['storySlug'] as String? ?? '',
        itinerarySlug: json['itinerarySlug'] as String? ?? '',
        title: json['title'] as String? ?? '',
        summary: json['summary'] as String? ?? '',
        coverUrl: json['coverUrl'] as String? ?? '',
        dayCount: (json['dayCount'] as num?)?.toInt() ?? 0,
        priceInr: (json['priceInr'] as num?)?.toInt() ?? 99,
        purchaseOnly: json['purchaseOnly'] as bool? ?? false,
        free: json['free'] as bool? ?? false,
        owned: json['owned'] as bool? ?? false,
        creatorName: json['creatorName'] as String? ?? '',
        match: json['match'] as String? ?? 'exact',
      );
}

class OwnedPurchase {
  const OwnedPurchase({
    required this.storySlug,
    required this.kind,
    required this.itemId,
    required this.title,
    required this.dayCount,
    required this.destinationName,
  });

  final String storySlug;
  final String kind;
  final String itemId;
  final String title;
  final int dayCount;
  final String destinationName;

  factory OwnedPurchase.fromJson(Map<String, dynamic> json) => OwnedPurchase(
        storySlug: json['storySlug'] as String? ?? '',
        kind: json['kind'] as String? ?? '',
        itemId: json['itemId'] as String? ?? '',
        title: json['title'] as String? ?? '',
        dayCount: (json['dayCount'] as num?)?.toInt() ?? 0,
        destinationName: json['destinationName'] as String? ?? '',
      );
}
