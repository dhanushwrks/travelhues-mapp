import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../planner/add_to_day.dart';
import '../planner/planner_models.dart';
import '../planner/planner_repository.dart';
import 'place_page_models.dart';
import 'place_parts.dart';

/// The trip someone came from to a page about a place. What they find there
/// goes straight onto a day. Without it the page plans a new trip.
class ForTrip extends InheritedWidget {
  const ForTrip({
    super.key,
    required this.planId,
    required this.day,
    required this.town,
    required super.child,
  });
  final String planId;

  /// The day they were looking at.
  final int day;

  /// The place as the trip calls it: Ubud, on the page about Bali.
  final String town;

  static ForTrip? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ForTrip>();

  static String link(
    StopPage page, {
    required String planId,
    required int day,
    required String town,
    int month = 0,
  }) => Uri(
    pathSegments: ['', page.kind, page.id],
    queryParameters: {
      'trip': planId,
      'day': '$day',
      'town': town,
      if (month > 0) 'month': '$month',
    },
  ).toString();

  /// [path] with the trip still in hand.
  static String keep(BuildContext context, String path) {
    final trip = of(context);
    if (trip == null) return path;
    return Uri.parse(path)
        .replace(
          queryParameters: {
            'trip': trip.planId,
            'day': '${trip.day}',
            'town': trip.town,
          },
        )
        .toString();
  }

  @override
  bool updateShouldNotify(ForTrip old) => false;
}

/// What to save when something of a page goes onto a day.
Map<String, dynamic> spotItemBody(
  int day,
  PlaceSpot s,
  String kind, [
  PlaceResult? pin,
]) => {
  'day': day,
  'kind': kind,
  'title': s.name,
  if (s.area.isNotEmpty) 'sub': s.area,
  'source': 'search',
  if (pin != null)
    'place': {
      'placeId': pin.placeId,
      'lat': pin.lat,
      'lng': pin.lng,
      'address': pin.address,
      'mapsUrl': pin.mapsUrl,
      'photoName': pin.photoName,
    },
};

String _plain(String text) =>
    text.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

/// Where Google has [s], so the day can show it on the map. Null when it is not
/// surely the same one: it goes on the day without a pin then.
PlaceResult? sameSpot(PlaceSpot s, List<PlaceResult> found) {
  final name = _plain(s.name);
  for (final r in found) {
    if (r.placeId.isEmpty || r.lat == null || r.lng == null) continue;
    final other = _plain(r.name);
    if (other.isEmpty || !(other.contains(name) || name.contains(other))) {
      continue;
    }
    // A few kilometres, for a beach or a mountain.
    if (s.lat != null &&
        s.lng != null &&
        ((r.lat! - s.lat!).abs() > 0.1 || (r.lng! - s.lng!).abs() > 0.1)) {
      continue;
    }
    return r;
  }
  return null;
}

/// Puts what a sheet shows onto a day of the trip.
class AddSpot extends ConsumerWidget {
  const AddSpot({
    super.key,
    required this.trip,
    required this.page,
    required this.spot,
    required this.kind,
  });
  final ForTrip trip;
  final GuidePage page;
  final PlaceSpot spot;
  final String kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) => HueButton(
    'Add to a day',
    icon: Icons.add_rounded,
    onPressed: () {
      // A tour starts at a hotel or a harbour: nothing to pin.
      final pin = kind == 'Activity'
          ? Future<PlaceResult?>.value()
          : ref
                .read(plannerRepositoryProvider)
                .searchAround(page.country, page.name, spot.name)
                .then(
                  (found) => sameSpot(spot, found.results),
                  onError: (_) => null,
                );
      addToDay(
        context,
        ref,
        trip.planId,
        name: spot.name,
        place: trip.town,
        suggest: trip.day,
        body: (day) async => spotItemBody(day, spot, kind, await pin),
        onAdded: () => Navigator.of(context).pop(),
      );
    },
  );
}

/// The way from a day of a trip to all about the place.
class ExplorePlace extends StatelessWidget {
  const ExplorePlace({
    super.key,
    required this.page,
    required this.country,
    required this.onTap,
  });
  final StopPage page;
  final String country;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.all(8),
    onTap: onTap,
    child: Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: SizedBox.square(
            dimension: 60,
            child: PagePhoto(
              PlaceAsk(name: page.name, place: page.name, destination: country),
              art: StockArt.forPlace('${page.name} $country'),
              credit: false,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Explore ${page.name}',
                style: Hue.body(16, weight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                'Sights, food, where to stay and tips',
                style: Hue.body(13, color: Hue.muted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Icon(Icons.chevron_right_rounded, color: Hue.muted),
      ],
    ),
  );
}

/// On a page we have not written in full: whose notes these are, and the page
/// of the island when there is one.
class NotWritten extends StatelessWidget {
  const NotWritten(this.page, {super.key});
  final GuidePage page;

  @override
  Widget build(BuildContext context) {
    final within = page.within;
    return HueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            page.wideParts.isEmpty
                ? 'We are still writing about ${page.name}. What to do, eat and book below is live.'
                : 'We are still writing about ${page.name}. What to do and book below is live, and some of the notes are for all of ${page.wide}.',
            style: Hue.body(14, color: Hue.ink2, height: 1.5),
          ),
          if (within != null) ...[
            const SizedBox(height: 12),
            HueButton(
              'Explore all of ${within.name}',
              secondary: true,
              onPressed: () =>
                  context.push(ForTrip.keep(context, '/place/${within.id}')),
            ),
          ],
        ],
      ),
    );
  }
}
