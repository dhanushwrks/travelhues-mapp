import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/person.dart';
import '../account/account_kit.dart';
import '../account/travel_picks.dart';
import '../creator_studio/studio_api.dart';
import '../onboarding/onboarding_kit.dart' show interestIcon;
import '../onboarding/waitlist_screen.dart' show allCountriesProvider;
import '../orders/orders_repository.dart';
import '../places/place_page_screen.dart' show guideCountriesProvider;
import '../planner/planner_models.dart';
import '../planner/planner_widgets.dart';

/// The same country under the names our trips and the list of countries use.
String _plain(String country) => switch (country.trim().toLowerCase()) {
  'turkey' || 'türkiye' => 'turkey',
  'korea' || 'south korea' => 'korea',
  final name => name,
};

/// The live trips on someone's page. Empty while they load.
List<TripCard> _tripsOf(WidgetRef ref, String username) => [
  for (final t
      in ref.watch(creatorPageProvider(username)).asData?.value.l('trips') ??
          const <Json>[])
    TripCard.fromJson(t),
];

/// Where a creator has been: a flag each, side by side, the ones with a trip
/// to take first. On their own page, a way to fill it in.
class CreatorBeen extends ConsumerWidget {
  const CreatorBeen({super.key, required this.person, required this.isOwn});
  final Person person;
  final bool isOwn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(allCountriesProvider).value ?? const <CountryItem>[];
    final trips = _tripsOf(ref, person.username);
    List<TripCard> there(String name) => [
      for (final t in trips)
        if (_plain(t.homeCountry) == _plain(name)) t,
    ];
    final been = [
      for (final code in person.countriesTraveled)
        all
                .where((c) => c.code.toUpperCase() == code.toUpperCase())
                .firstOrNull ??
            CountryItem(code: code, name: code.toUpperCase()),
    ];
    if (been.isEmpty) {
      if (!isOwn) return const SizedBox.shrink();
      final toTrips = {
        for (final c in all)
          if (there(c.name).isNotEmpty) c.code.toUpperCase(),
      };
      return HueNote(
        icon: Icons.flag_outlined,
        title: 'Show where you have been',
        sub: toTrips.isEmpty ? 'Travellers trust someone who has been there.' : 'We ticked the countries of your trips. Check them and add the rest.',
        onTap: () => pickVisited(context, ref, person, also: toTrips),
      );
    }
    final row = [
      for (final c in been)
        if (there(c.name).isNotEmpty) c,
      for (final c in been)
        if (there(c.name).isEmpty) c,
    ];
    final n = been.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueSectionHeader(
          'Been to $n ${n == 1 ? 'country' : 'countries'}',
          action: isOwn ? 'Change' : null,
          onAction: () => pickVisited(context, ref, person),
        ),
        const SizedBox(height: 12),
        HueRail(
          height: 62 + MediaQuery.textScalerOf(context).scale(44),
          children: [
            for (final c in row)
              _Flag(
                country: c,
                trips: there(c.name).length,
                onTap: () => _open(context, c, there(c.name)),
              ),
          ],
        ),
      ],
    );
  }

  void _open(
    BuildContext context,
    CountryItem country,
    List<TripCard> trips,
  ) => showHueSheet<void>(
    context,
    title: '${country.flag} ${country.name}'.trim(),
    sub: trips.isEmpty
        ? '${firstName(person)} has been here. No trip from here yet.'
        : '${firstName(person)}\u2019s ${trips.length == 1 ? 'trip' : 'trips'} there',
    builder: (_, _) => _There(country: country, trips: trips),
  );
}

String firstName(Person person) => person.displayName.split(' ').first;

class _Flag extends StatelessWidget {
  const _Flag({
    required this.country,
    required this.trips,
    required this.onTap,
  });
  final CountryItem country;
  final int trips;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 104,
    child: HueCard(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      radius: 20,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            country.flag.isEmpty ? '\u{1F4CD}' : country.flag,
            textScaler: TextScaler.noScaling,
            style: const TextStyle(fontSize: 30, height: 1.2),
          ),
          const SizedBox(height: 4),
          Text(
            country.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Hue.body(13, weight: FontWeight.w700, height: 1.25),
          ),
          if (trips > 0)
            Text(
              trips == 1 ? '1 trip' : '$trips trips',
              style: Hue.body(12, color: Hue.link, height: 1.3),
            ),
        ],
      ),
    ),
  );
}

/// One country on a creator's page: their trips there, and what we know of it.
class _There extends ConsumerWidget {
  const _There({required this.country, required this.trips});
  final CountryItem country;
  final List<TripCard> trips;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final guides = ref.watch(guideCountriesProvider).asData?.value ?? const {};
    final page = guides.entries
        .where((e) => _plain(e.key) == _plain(country.name))
        .firstOrNull
        ?.value;
    final creator = ref.watch(sessionProvider).value?.role == SessionRole.tcc;
    void go(String path) {
      final router = GoRouter.of(context);
      Navigator.of(context).pop();
      router.push(path);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final t in trips) ...[
          TripRow(trip: t, onTap: () => go('/t/${t.id}')),
          const SizedBox(height: 10),
        ],
        if (page != null) ...[
          HueCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            onTap: () => go('/country/$page'),
            child: Row(
              children: [
                Icon(Icons.map_outlined, color: Hue.link),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'About ${country.name}',
                    style: Hue.body(15, weight: FontWeight.w700),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: Hue.muted),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        // Creators build trips instead.
        if (!creator)
          HueButton(
            'Plan a trip to ${country.name}',
            onPressed: () =>
                go('/trips/new?to=${Uri.encodeQueryComponent(country.name)}'),
          ),
      ],
    );
  }
}

/// What a creator travels for: food, hikes, cities.
class CreatorExplores extends StatelessWidget {
  const CreatorExplores({super.key, required this.person});
  final Person person;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'How ${firstName(person)} explores',
        style: Hue.body(13, color: Hue.muted),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final interest in person.hobbies)
            Container(
              padding: const EdgeInsets.fromLTRB(10, 7, 13, 7),
              decoration: BoxDecoration(
                color: Hue.mint,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(interestIcon(interest), size: 18, color: Hue.green),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      interest,
                      style: Hue.body(
                        13,
                        weight: FontWeight.w700,
                        color: Hue.green,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ],
  );
}

/// A trip in one line, where many are listed.
class TripRow extends StatelessWidget {
  const TripRow({super.key, required this.trip, required this.onTap});
  final TripCard trip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.all(12),
    onTap: onTap,
    child: Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox.square(dimension: 68, child: StockArt(trip.cover)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                trip.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(15, weight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                '${dayCount(trip.days)} · ${trip.where}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(12, color: Hue.muted),
              ),
              const SizedBox(height: 4),
              Text(
                priceText(trip.price),
                style: Hue.body(13, weight: FontWeight.w700, color: Hue.link),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
