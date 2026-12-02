/// Affiliate stay or activity from the TravelHues partner account, shown as a
/// "similar / nearby" card under a creator spot.
class Listing {
  const Listing({
    required this.id,
    required this.kind,
    required this.title,
    required this.bookPath,
    this.summary = '',
    this.imageUrl = '',
    this.partnerName = 'Partner',
    this.city = '',
    this.priceInr = 0,
    this.priceUnit = 'night',
    this.rating = 0,
    this.reviewCount = 0,
    this.distanceKm = 0,
  });

  final String id;

  /// `stay` or `activity`.
  final String kind;
  final String title;
  final String summary;
  final String imageUrl;
  final String partnerName;
  final String city;
  final int priceInr;
  final String priceUnit;
  final double rating;
  final int reviewCount;
  final double distanceKm;

  /// Relative path of the tracked redirect; prefix with the API base.
  final String bookPath;

  bool get isStay => kind == 'stay';

  static Listing? tryParse(Object? raw) {
    if (raw is! Map) return null;
    String str(String key) => (raw[key] as String?)?.trim() ?? '';
    final id = str('id');
    final title = str('title');
    final bookPath = str('bookPath');
    if (id.isEmpty || title.isEmpty || bookPath.isEmpty) return null;
    return Listing(
      id: id,
      kind: str('kind') == 'activity' ? 'activity' : 'stay',
      title: title,
      bookPath: bookPath,
      summary: str('summary'),
      imageUrl: str('imageUrl'),
      partnerName: str('partnerName').isEmpty ? 'Partner' : str('partnerName'),
      city: str('city'),
      priceInr: (raw['priceInr'] as num?)?.toInt() ?? 0,
      priceUnit: str('priceUnit') == 'person' ? 'person' : 'night',
      rating: (raw['rating'] as num?)?.toDouble() ?? 0,
      reviewCount: (raw['reviewCount'] as num?)?.toInt() ?? 0,
      distanceKm: (raw['distanceKm'] as num?)?.toDouble() ?? 0,
    );
  }
}

class NearbyListings {
  const NearbyListings({this.stays = const [], this.activities = const []});

  final List<Listing> stays;
  final List<Listing> activities;

  static List<Listing> _list(Object? raw) =>
      (raw is List ? raw : const []).map(Listing.tryParse).whereType<Listing>().toList();

  factory NearbyListings.fromJson(Map<String, dynamic> json) {
    return NearbyListings(
      stays: _list(json['stays']),
      activities: _list(json['activities']),
    );
  }
}

class ListingRow {
  const ListingRow(this.title, this.items);

  final String title;
  final List<Listing> items;
}

/// Same-kind row first ("Similar stays nearby" on a stay), then the other kind.
/// Food, sightseeing and shops get stays first because that is the bigger booking.
List<ListingRow> listingRows(String spotType, NearbyListings data) {
  final stays = ListingRow(
    spotType == 'stay' ? 'Similar stays nearby' : 'Stays nearby',
    data.stays,
  );
  final activities = ListingRow(
    spotType == 'activity' ? 'Similar activities nearby' : 'Things to do nearby',
    data.activities,
  );
  final rows = spotType == 'activity' ? [activities, stays] : [stays, activities];
  return rows.where((row) => row.items.isNotEmpty).toList();
}
