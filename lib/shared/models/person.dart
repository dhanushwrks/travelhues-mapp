import 'story.dart';

class SocialLink {
  const SocialLink({required this.platform, required this.url});

  final String platform;
  final String url;

  Map<String, dynamic> toJson() => {'platform': platform, 'url': url};

  factory SocialLink.fromJson(Map<String, dynamic> json) => SocialLink(
        platform: json['platform'] as String? ?? 'website',
        url: json['url'] as String? ?? '',
      );
}

class Person {
  const Person({
    required this.username,
    required this.displayName,
    required this.headline,
    required this.bio,
    required this.avatarUrl,
    required this.coverUrl,
    required this.role,
    this.homeAirport = '',
    this.homeCity = '',
    this.email = '',
    this.country = '',
    this.hobbies = const [],
    this.countriesTraveled = const [],
    this.socials = const [],
    this.hidden = false,
    this.introVideoUrl = '',
    this.dateOfBirth = '',
    this.hasPassword = true,
    this.canChangeUsername = false,
    this.storyCount = 0,
    this.spotCount = 0,
    this.itineraryCount = 0,
    this.stories = const [],
  });

  final String username;
  final String displayName;
  final String headline;
  final String bio;
  final String avatarUrl;
  final String coverUrl;
  final String role;
  final String homeAirport;

  /// The town they live in; only on your own profile.
  final String homeCity;
  final String email;
  final String country;
  final List<String> hobbies;
  final List<String> countriesTraveled;
  final List<SocialLink> socials;
  final bool hidden;
  final String introVideoUrl;

  /// `YYYY-MM-DD`; only present on your own profile.
  final String dateOfBirth;

  /// False for Google-only accounts until they set a password.
  final bool hasPassword;

  /// Creators can always change it; travelers once.
  final bool canChangeUsername;
  final int storyCount;
  final int spotCount;
  final int itineraryCount;
  final List<Story> stories;

  bool get isCreator => role == 'tcc';

  factory Person.fromJson(Map<String, dynamic> json) {
    final counts = (json['counts'] as Map?)?.cast<String, dynamic>() ?? const {};
    List<String> strings(Object? value) =>
        (value as List?)?.map((e) => '$e').toList() ?? const [];
    return Person(
      username: json['username'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      headline: json['headline'] as String? ?? '',
      bio: json['bio'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String? ?? '',
      coverUrl: json['coverUrl'] as String? ?? '',
      role: json['role'] as String? ?? 'traveler',
      homeAirport: json['homeAirport'] as String? ?? '',
      homeCity: json['homeCity'] as String? ?? '',
      email: json['email'] as String? ?? '',
      country: json['country'] as String? ?? '',
      hobbies: strings(json['hobbies']),
      countriesTraveled: strings(json['countriesTraveled']),
      socials: (json['socials'] as List?)
              ?.whereType<Map>()
              .map((e) => SocialLink.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          const [],
      hidden: json['hidden'] as bool? ?? false,
      introVideoUrl: json['introVideoUrl'] as String? ?? '',
      dateOfBirth: json['dateOfBirth'] as String? ?? '',
      hasPassword: json['hasPassword'] as bool? ?? true,
      canChangeUsername:
          json['canChangeUsername'] as bool? ?? (json['role'] == 'tcc'),
      storyCount: (counts['stories'] as num?)?.toInt() ?? 0,
      spotCount: (counts['spots'] as num?)?.toInt() ?? 0,
      itineraryCount: (counts['itineraries'] as num?)?.toInt() ?? 0,
      stories: (json['stories'] as List?)
              ?.whereType<Map>()
              .map((e) => Story.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          const [],
    );
  }
}

class CountryItem {
  const CountryItem({required this.code, required this.name, this.flag = ''});

  final String code;
  final String name;
  final String flag;

  factory CountryItem.fromJson(Map<String, dynamic> json) {
    return CountryItem(
      code: json['code'] as String? ?? '',
      name: json['name'] as String? ?? '',
      flag: json['flag'] as String? ?? '',
    );
  }
}

class FlightDeal {
  const FlightDeal({
    required this.id,
    required this.originIata,
    required this.destinationIata,
    required this.destinationCity,
    required this.destinationCountry,
    required this.priceInr,
    required this.listPriceInr,
    required this.offerPercent,
    required this.headline,
    required this.subtitle,
    required this.airlineName,
    required this.travelMonthLabel,
    required this.stopsLabel,
    required this.cabinClass,
    required this.baggageSummary,
    required this.departureDate,
    required this.returnDate,
    required this.affiliateUrl,
    required this.storyCreatorUsername,
    required this.storySlug,
  });

  final String id;
  final String originIata;
  final String destinationIata;
  final String destinationCity;
  final String destinationCountry;
  final int priceInr;
  final int listPriceInr;
  final int offerPercent;
  final String headline;
  final String subtitle;
  final String airlineName;
  final String travelMonthLabel;
  final String stopsLabel;
  final String cabinClass;
  final String baggageSummary;
  final String departureDate;
  final String returnDate;
  final String affiliateUrl;
  final String storyCreatorUsername;
  final String storySlug;

  factory FlightDeal.fromJson(Map<String, dynamic> json) {
    return FlightDeal(
      id: json['id'] as String? ?? '',
      originIata: json['originIata'] as String? ?? '',
      destinationIata: json['destinationIata'] as String? ?? '',
      destinationCity: json['destinationCity'] as String? ?? '',
      destinationCountry: json['destinationCountry'] as String? ?? '',
      priceInr: (json['priceInr'] as num?)?.toInt() ?? 0,
      listPriceInr: (json['listPriceInr'] as num?)?.toInt() ?? 0,
      offerPercent: (json['offerPercent'] as num?)?.toInt() ?? 0,
      headline: json['headline'] as String? ?? '',
      subtitle: json['subtitle'] as String? ?? '',
      airlineName: json['airlineName'] as String? ?? '',
      travelMonthLabel: json['travelMonthLabel'] as String? ?? '',
      stopsLabel: json['stopsLabel'] as String? ?? '',
      cabinClass: json['cabinClass'] as String? ?? '',
      baggageSummary: json['baggageSummary'] as String? ?? '',
      departureDate: json['departureDate'] as String? ?? '',
      returnDate: json['returnDate'] as String? ?? '',
      affiliateUrl: json['affiliateUrl'] as String? ?? '',
      storyCreatorUsername: json['storyCreatorUsername'] as String? ?? '',
      storySlug: json['storySlug'] as String? ?? '',
    );
  }
}

class CreatorListItem {
  const CreatorListItem({
    required this.username,
    required this.displayName,
    required this.avatarUrl,
    required this.coverUrl,
    required this.blurb,
    required this.stories,
    this.introVideoUrl = '',
    this.countries = 0,
    this.spots = 0,
    this.itineraries = 0,
    this.blogs = 0,
    this.trips = 0,
    this.rating,
    this.reviews = 0,
    this.instagram = '',
    this.dm,
  });

  final String username;
  final String displayName;
  final String avatarUrl;
  final String coverUrl;
  final String blurb;
  final String introVideoUrl;
  final int stories;
  final int countries;
  final int spots;
  final int itineraries;
  final int blogs;

  /// Live trips travelers can plan from.
  final int trips;

  /// The average of [reviews], from travelers who used their trips.
  final double? rating;
  final int reviews;

  /// Their Instagram name, from the link on their profile.
  final String instagram;

  /// The Priority DM they offer now; null when they take no questions.
  final Map<String, dynamic>? dm;

  bool get hasIntro => introVideoUrl.trim().isNotEmpty;

  factory CreatorListItem.fromJson(Map<String, dynamic> json) {
    return CreatorListItem(
      username: json['username'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String? ?? '',
      coverUrl: json['coverUrl'] as String? ?? '',
      blurb: json['blurb'] as String? ?? '',
      introVideoUrl: json['introVideoUrl'] as String? ?? '',
      stories: (json['stories'] as num?)?.toInt() ?? 0,
      countries: (json['countries'] as num?)?.toInt() ?? 0,
      spots: (json['spots'] as num?)?.toInt() ?? 0,
      itineraries: (json['itineraries'] as num?)?.toInt() ?? 0,
      blogs: (json['blogs'] as num?)?.toInt() ?? 0,
      trips: (json['trips'] as num?)?.toInt() ?? 0,
      rating: (json['rating'] as num?)?.toDouble(),
      reviews: (json['reviews'] as num?)?.toInt() ?? 0,
      instagram: json['instagram'] as String? ?? '',
      dm: (json['dm'] as Map?)?.cast<String, dynamic>(),
    );
  }
}

class CreatorsPage {
  const CreatorsPage({
    required this.page,
    required this.limit,
    required this.total,
    required this.hasMore,
    required this.items,
    this.paymentsOpen = false,
  });

  final int page;
  final int limit;
  final int total;
  final bool hasMore;
  final List<CreatorListItem> items;

  /// Whether a question can be sent at all.
  final bool paymentsOpen;

  factory CreatorsPage.fromJson(Map<String, dynamic> json) {
    return CreatorsPage(
      page: (json['page'] as num?)?.toInt() ?? 1,
      limit: (json['limit'] as num?)?.toInt() ?? 8,
      total: (json['total'] as num?)?.toInt() ?? 0,
      hasMore: json['hasMore'] as bool? ?? false,
      paymentsOpen: json['paymentsOpen'] as bool? ?? false,
      items: (json['items'] as List?)
              ?.whereType<Map>()
              .map((e) => CreatorListItem.fromJson(e.cast<String, dynamic>()))
              .toList() ??
          const [],
    );
  }
}
