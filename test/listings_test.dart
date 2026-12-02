import 'package:flutter_test/flutter_test.dart';
import 'package:travelhues_mapp/shared/models/listing.dart';

Map<String, dynamic> raw(String id, String kind) => {
      'id': id,
      'kind': kind,
      'title': 'Place $id',
      'bookPath': '/r/listings/$id/book',
      'priceInr': 4200,
      'rating': 4.6,
      'distanceKm': 1.6,
    };

void main() {
  test('parses nearby listings and skips malformed rows', () {
    final data = NearbyListings.fromJson({
      'stays': [raw('a', 'stay'), {'id': '', 'title': 'x'}],
      'activities': [raw('b', 'activity')],
    });
    expect(data.stays.map((e) => e.id), ['a']);
    expect(data.activities.single.isStay, isFalse);
    expect(data.stays.single.priceInr, 4200);
  });

  test('stay spot leads with similar stays, activity spot with activities', () {
    final data = NearbyListings.fromJson({
      'stays': [raw('a', 'stay')],
      'activities': [raw('b', 'activity')],
    });
    expect(listingRows('stay', data).map((r) => r.title), ['Similar stays nearby', 'Things to do nearby']);
    expect(listingRows('activity', data).map((r) => r.title), ['Similar activities nearby', 'Stays nearby']);
    expect(listingRows('food', data).first.title, 'Stays nearby');
  });

  test('drops empty rows', () {
    final data = NearbyListings.fromJson({'stays': [], 'activities': [raw('b', 'activity')]});
    expect(listingRows('stay', data).map((r) => r.title), ['Things to do nearby']);
  });
}
