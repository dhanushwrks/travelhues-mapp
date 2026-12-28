import 'person.dart';

/// A saved or liked find / itinerary from `/marks`.
class ContentMark {
  const ContentMark({
    required this.action,
    required this.kind,
    required this.storySlug,
    required this.itinerarySlug,
    required this.spotId,
    required this.title,
    required this.storyTitle,
    this.homeCountry = '',
  });

  final String action; // like | save
  final String kind; // itinerary | spot
  final String storySlug;
  final String itinerarySlug;
  final String spotId;
  final String title;
  final String storyTitle;

  /// What it is grouped by under Saved.
  final String homeCountry;

  bool get isSpot => kind == 'spot';

  factory ContentMark.fromJson(Map<String, dynamic> json) => ContentMark(
        action: json['action'] as String? ?? 'save',
        kind: json['kind'] as String? ?? 'spot',
        storySlug: json['storySlug'] as String? ?? '',
        itinerarySlug: json['itinerarySlug'] as String? ?? '',
        spotId: json['spotId'] as String? ?? '',
        title: json['title'] as String? ?? '',
        storyTitle: json['storyTitle'] as String? ?? '',
        homeCountry: json['homeCountry'] as String? ?? '',
      );
}

/// Prefill that the desk attached to a creator invite link.
class InvitePrefill {
  const InvitePrefill({
    this.name = '',
    this.country = '',
    this.dateOfBirth = '',
    this.socials = const [],
    this.handle = '',
    this.bio = '',
    this.hobbies = const [],
    this.countriesTraveled = const [],
  });

  final String name;
  final String country;
  final String dateOfBirth;
  final List<SocialLink> socials;
  final String handle;
  final String bio;
  final List<String> hobbies;
  final List<String> countriesTraveled;

  factory InvitePrefill.fromJson(Map<String, dynamic> json) {
    List<String> strings(Object? value) =>
        (value as List?)?.map((e) => '$e').toList() ?? const [];
    return InvitePrefill(
      name: json['name'] as String? ?? '',
      country: json['country'] as String? ?? '',
      dateOfBirth: json['dateOfBirth'] as String? ?? '',
      socials: (json['socials'] as List?)
              ?.whereType<Map>()
              .map((e) => SocialLink.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          const [],
      handle: json['handle'] as String? ?? '',
      bio: json['bio'] as String? ?? '',
      hobbies: strings(json['hobbies']),
      countriesTraveled: strings(json['countriesTraveled']),
    );
  }
}

/// Result of opening an invite link: either usable, or closed with a reason.
class InviteLookup {
  const InviteLookup.open(this.prefill) : closedReason = null;
  const InviteLookup.closed(this.closedReason) : prefill = null;

  final InvitePrefill? prefill;
  final String? closedReason;

  bool get isOpen => closedReason == null;
}

class WaitlistEntry {
  const WaitlistEntry({
    required this.id,
    required this.status,
    required this.createdAt,
    required this.name,
    required this.country,
    required this.handle,
    required this.bio,
    required this.socials,
    required this.hobbies,
  });

  final String id;
  final String status; // pending | accepted | declined
  final String createdAt;
  final String name;
  final String country;
  final String handle;
  final String bio;
  final List<SocialLink> socials;
  final List<String> hobbies;

  factory WaitlistEntry.fromJson(Map<String, dynamic> json) => WaitlistEntry(
        id: json['id'] as String? ?? '',
        status: json['status'] as String? ?? 'pending',
        createdAt: json['createdAt'] as String? ?? '',
        name: json['name'] as String? ?? '',
        country: json['country'] as String? ?? '',
        handle: json['handle'] as String? ?? '',
        bio: json['bio'] as String? ?? '',
        socials: (json['socials'] as List?)
                ?.whereType<Map>()
                .map((e) => SocialLink.fromJson(e.cast<String, dynamic>()))
                .toList() ??
            const [],
        hobbies: (json['hobbies'] as List?)?.map((e) => '$e').toList() ?? const [],
      );
}

class CreatorInvite {
  const CreatorInvite({
    required this.token,
    required this.url,
    required this.expiresAt,
    required this.usedAt,
    required this.waitlistId,
  });

  final String token;
  final String url;
  final String expiresAt;
  final String? usedAt;
  final String? waitlistId;

  bool get used => usedAt != null;
  bool get expired =>
      (DateTime.tryParse(expiresAt) ?? DateTime.now()).isBefore(DateTime.now());

  factory CreatorInvite.fromJson(Map<String, dynamic> json) => CreatorInvite(
        token: json['token'] as String? ?? '',
        url: json['url'] as String? ?? '',
        expiresAt: json['expiresAt'] as String? ?? '',
        usedAt: json['usedAt'] as String?,
        waitlistId: json['waitlistId'] as String?,
      );
}
