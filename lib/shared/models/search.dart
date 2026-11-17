class SearchHit {
  const SearchHit({
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    required this.country,
    required this.spotType,
    required this.code,
    required this.storySlug,
    required this.spotId,
    required this.itinerarySlug,
    required this.username,
  });

  final String kind;
  final String title;
  final String subtitle;
  final String imageUrl;
  final String country;
  final String spotType;
  final String code;
  final String storySlug;
  final String spotId;
  final String itinerarySlug;
  final String username;

  factory SearchHit.fromJson(Map<String, dynamic> json) {
    return SearchHit(
      kind: json['kind'] as String? ?? '',
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String? ?? '',
      imageUrl: json['imageUrl'] as String? ?? '',
      country: json['country'] as String? ?? '',
      spotType: json['spotType'] as String? ?? '',
      code: json['code'] as String? ?? '',
      storySlug: json['storySlug'] as String? ?? '',
      spotId: json['spotId'] as String? ?? '',
      itinerarySlug: json['itinerarySlug'] as String? ?? '',
      username: json['username'] as String? ?? '',
    );
  }
}

class SearchPage {
  const SearchPage({
    required this.page,
    required this.hasMore,
    required this.total,
    required this.items,
  });

  final int page;
  final bool hasMore;
  final int total;
  final List<SearchHit> items;

  factory SearchPage.fromJson(Map<String, dynamic> json) {
    return SearchPage(
      page: (json['page'] as num?)?.toInt() ?? 1,
      hasMore: json['hasMore'] as bool? ?? false,
      total: (json['total'] as num?)?.toInt() ?? 0,
      items: (json['items'] as List?)
              ?.whereType<Map>()
              .map((e) => SearchHit.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          const [],
    );
  }
}
