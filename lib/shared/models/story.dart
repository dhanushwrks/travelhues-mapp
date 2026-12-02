class Creator {
  const Creator({
    required this.username,
    required this.displayName,
    required this.bio,
    required this.avatarUrl,
  });

  final String username;
  final String displayName;
  final String bio;
  final String avatarUrl;

  factory Creator.fromJson(Map<String, dynamic> json) {
    return Creator(
      username: json['username'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      bio: json['bio'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String? ?? '',
    );
  }
}

class Destination {
  const Destination({
    required this.name,
    required this.country,
    required this.lat,
    required this.lng,
  });

  final String name;
  final String country;
  final double lat;
  final double lng;

  factory Destination.fromJson(Map<String, dynamic> json) {
    return Destination(
      name: json['name'] as String? ?? '',
      country: json['country'] as String? ?? '',
      lat: readCoord(json['lat'] ?? json['latitude']),
      lng: readCoord(json['lng'] ?? json['longitude']),
    );
  }
}

/// A stored latitude or longitude. Accepts a number or a numeric string.
double readCoord(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim()) ?? 0;
  return 0;
}

class Spot {
  const Spot({
    required this.id,
    required this.type,
    required this.title,
    required this.description,
    required this.images,
    required this.lat,
    required this.lng,
    required this.address,
    required this.avgMinutes,
    required this.avgCostThb,
    required this.tags,
    this.locked = false,
    this.purchaseOnly = false,
    this.archived = false,
    this.priceInr = 99,
  });

  final String id;
  final String type;
  final String title;
  final String description;
  final List<String> images;
  final double lat;
  final double lng;
  final String address;
  final int avgMinutes;
  final int avgCostThb;
  final List<String> tags;
  final bool locked;
  final bool purchaseOnly;
  final bool archived;
  final int priceInr;

  factory Spot.fromJson(Map<String, dynamic> json) {
    return Spot(
      id: json['id'] as String? ?? '',
      type: json['type'] as String? ?? 'activity',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      images: (json['images'] as List?)?.map((e) => '$e').toList() ?? const [],
      lat: readCoord(json['lat'] ?? json['latitude']),
      lng: readCoord(json['lng'] ?? json['longitude']),
      address: json['address'] as String? ?? '',
      avgMinutes: (json['avgMinutes'] as num?)?.toInt() ?? 0,
      avgCostThb: (json['avgCostThb'] as num?)?.toInt() ?? 0,
      tags: (json['tags'] as List?)?.map((e) => '$e').toList() ?? const [],
      locked: json['locked'] as bool? ?? false,
      purchaseOnly: json['purchaseOnly'] as bool? ?? false,
      archived: json['archived'] as bool? ?? false,
      priceInr: (json['priceInr'] as num?)?.toInt() ?? 99,
    );
  }
}

class Itinerary {
  const Itinerary({
    required this.slug,
    required this.title,
    required this.summary,
    required this.coverUrl,
    required this.dayCount,
    this.locked = false,
    this.purchaseOnly = false,
    this.archived = false,
    this.priceInr = 99,
    this.raw = const {},
  });

  final String slug;
  final String title;
  final String summary;
  final String coverUrl;
  final int dayCount;
  final bool locked;
  final bool purchaseOnly;
  final bool archived;
  final int priceInr;

  /// The full server JSON (days, blocks, reservations) so the studio can edit
  /// a plan without dropping fields this screen does not show.
  final Map<String, dynamic> raw;

  factory Itinerary.fromJson(Map<String, dynamic> json) {
    final days = json['days'] as List? ?? const [];
    return Itinerary(
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      summary: json['summary'] as String? ?? '',
      coverUrl: json['coverUrl'] as String? ?? '',
      dayCount: days.length,
      locked: json['locked'] as bool? ?? false,
      purchaseOnly: json['purchaseOnly'] as bool? ?? false,
      archived: json['archived'] as bool? ?? false,
      priceInr: (json['priceInr'] as num?)?.toInt() ?? 99,
      raw: json,
    );
  }
}

class StoryBlog {
  const StoryBlog({
    required this.slug,
    required this.title,
    required this.body,
    this.coverUrl = '',
    this.locked = false,
    this.archived = false,
    this.purchaseOnly = false,
    this.priceInr = 99,
  });

  final String slug;
  final String title;
  final String body;
  final String coverUrl;
  final bool locked;
  final bool archived;
  final bool purchaseOnly;
  final int priceInr;

  factory StoryBlog.fromJson(Map<String, dynamic> json) {
    return StoryBlog(
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      coverUrl: json['coverUrl'] as String? ?? '',
      locked: json['locked'] as bool? ?? false,
      archived: json['archived'] as bool? ?? false,
      purchaseOnly: json['purchaseOnly'] as bool? ?? false,
      priceInr: (json['priceInr'] as num?)?.toInt() ?? 99,
    );
  }
}

/// A shared trip as seen from the signed-in traveller's side.
class StoryCollab {
  const StoryCollab({
    required this.role,
    required this.members,
    required this.ownerName,
    this.setupStep = 'done',
    this.startDate = '',
    this.days = 0,
    this.origin = '',
  });

  /// `owner`, `editor` or `viewer`.
  final String role;
  final int members;
  final String ownerName;
  final String setupStep;
  final String startDate;
  final int days;
  final String origin;

  bool get setupOpen => setupStep.isNotEmpty && setupStep != 'done';

  factory StoryCollab.fromJson(Map<String, dynamic> json) => StoryCollab(
        role: json['role'] as String? ?? 'owner',
        members: (json['members'] as num?)?.toInt() ?? 1,
        ownerName: json['ownerName'] as String? ?? '',
        setupStep: json['setupStep'] as String? ?? 'done',
        startDate: json['startDate'] as String? ?? '',
        days: (json['days'] as num?)?.toInt() ?? 0,
        origin: json['origin'] as String? ?? '',
      );
}

class Story {
  const Story({
    required this.slug,
    required this.title,
    required this.summary,
    required this.coverUrl,
    required this.destination,
    required this.creator,
    required this.spots,
    required this.itineraries,
    this.images = const [],
    this.blogs = const [],
    this.highlightVideoUrl = '',
    this.highlightStreamUrl = '',
    this.archived = false,
    this.collab,
  });

  final String slug;
  final String title;
  final String summary;
  final String coverUrl;
  final List<String> images;
  final Destination destination;
  final Creator creator;
  final List<Spot> spots;
  final List<Itinerary> itineraries;
  final List<StoryBlog> blogs;
  final String highlightVideoUrl;
  final String highlightStreamUrl;
  final bool archived;

  /// Set on personal trips: the viewer's role and how many travellers share it.
  final StoryCollab? collab;

  /// Trips you were invited to are not yours to archive or hand out.
  bool get isOwner => collab == null || collab!.role == 'owner';
  bool get isViewer => collab?.role == 'viewer';
  bool get isShared => (collab?.members ?? 1) > 1;

  factory Story.fromJson(Map<String, dynamic> json) {
    return Story(
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      summary: json['summary'] as String? ?? '',
      coverUrl: json['coverUrl'] as String? ?? '',
      images: (json['images'] as List?)?.map((e) => '$e').toList() ?? const [],
      destination: Destination.fromJson(
        (json['destination'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      creator: Creator.fromJson(
        (json['creator'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      spots: (json['spots'] as List?)
              ?.whereType<Map>()
              .map((e) => Spot.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          const [],
      itineraries: (json['itineraries'] as List?)
              ?.whereType<Map>()
              .map((e) => Itinerary.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          const [],
      blogs: (json['blogs'] as List?)
              ?.whereType<Map>()
              .map((e) => StoryBlog.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          const [],
      highlightVideoUrl: json['highlightVideoUrl'] as String? ?? '',
      highlightStreamUrl: json['highlightStreamUrl'] as String? ?? '',
      archived: json['archived'] as bool? ?? false,
      collab: json['collab'] is Map
          ? StoryCollab.fromJson((json['collab'] as Map).cast<String, dynamic>())
          : null,
    );
  }
}
