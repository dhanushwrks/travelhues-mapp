import 'story.dart';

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
    this.email = '',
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
  final String email;
  final List<Story> stories;

  factory Person.fromJson(Map<String, dynamic> json) {
    return Person(
      username: json['username'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      headline: json['headline'] as String? ?? '',
      bio: json['bio'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String? ?? '',
      coverUrl: json['coverUrl'] as String? ?? '',
      role: json['role'] as String? ?? 'traveler',
      homeAirport: json['homeAirport'] as String? ?? '',
      email: json['email'] as String? ?? '',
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
  });

  final String username;
  final String displayName;
  final String avatarUrl;
  final String coverUrl;
  final String blurb;
  final int stories;

  factory CreatorListItem.fromJson(Map<String, dynamic> json) {
    return CreatorListItem(
      username: json['username'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String? ?? '',
      coverUrl: json['coverUrl'] as String? ?? '',
      blurb: json['blurb'] as String? ?? '',
      stories: (json['stories'] as num?)?.toInt() ?? 0,
    );
  }
}
