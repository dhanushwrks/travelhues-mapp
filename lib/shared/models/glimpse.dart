class GlimpseLink {
  const GlimpseLink({
    required this.kind,
    required this.storySlug,
    required this.label,
    this.itinerarySlug,
    this.spotId,
  });

  final String kind;
  final String storySlug;
  final String? itinerarySlug;
  final String? spotId;
  final String label;

  factory GlimpseLink.fromJson(Map<String, dynamic> json) {
    return GlimpseLink(
      kind: json['kind'] as String? ?? 'story',
      storySlug: json['storySlug'] as String? ?? '',
      itinerarySlug: json['itinerarySlug'] as String?,
      spotId: json['spotId'] as String?,
      label: json['label'] as String? ?? '',
    );
  }
}

class Glimpse {
  const Glimpse({
    required this.id,
    required this.username,
    required this.displayName,
    required this.avatarUrl,
    required this.caption,
    required this.videoUrl,
    required this.posterUrl,
    required this.country,
    required this.likes,
    required this.liked,
    this.streamUrl = '',
    this.link,
  });

  final String id;
  final String username;
  final String displayName;
  final String avatarUrl;
  final String caption;
  final String videoUrl;
  final String streamUrl;
  final String posterUrl;
  final String country;
  final GlimpseLink? link;
  final int likes;
  final bool liked;

  String get playUrl => streamUrl.isNotEmpty ? streamUrl : videoUrl;

  factory Glimpse.fromJson(Map<String, dynamic> json) {
    final linkJson = json['link'];
    return Glimpse(
      id: json['id'] as String? ?? '',
      username: json['username'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String? ?? '',
      caption: json['caption'] as String? ?? '',
      videoUrl: json['videoUrl'] as String? ?? '',
      streamUrl: json['streamUrl'] as String? ?? '',
      posterUrl: json['posterUrl'] as String? ?? '',
      country: json['country'] as String? ?? '',
      likes: (json['likes'] as num?)?.toInt() ?? 0,
      liked: json['liked'] as bool? ?? false,
      link: linkJson is Map
          ? GlimpseLink.fromJson(linkJson.cast<String, dynamic>())
          : null,
    );
  }
}
