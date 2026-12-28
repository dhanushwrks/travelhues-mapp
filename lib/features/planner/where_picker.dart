import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import 'new_trip_screen.dart' show areasProvider, newTripProvider;
import 'planner_models.dart';
import 'planner_repository.dart';
import 'route_list.dart';
import 'travel_booking.dart' show tripInput;

/// The API plans trips of up to this many.
const maxTripPlaces = 12;
const maxTripCountries = 8;

String _plain(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'[^\p{L}]', unicode: true), '');

const _spellings = {'macau': 'macao', 'southkorea': 'korea'};

/// "korea-Hongkong-macau" is three countries when we know every part of it.
/// Anything else stays one place, as it was typed.
List<String> splitPlaces(String text, List<String> known) {
  String? ours(String part) {
    final plain = _plain(part);
    final name = _spellings[plain] ?? plain;
    return known.where((k) => _plain(k) == name).firstOrNull;
  }

  final typed = text.trim();
  if (typed.isEmpty) return const [];
  if (ours(typed) case final one?) return [one];
  final parts = [
    for (final p in typed.split(
      RegExp(r'\s*(?:,|;|/|\+|&|-|–|\band\b|\bthen\b|\bto\b)\s*'),
    ))
      if (p.isNotEmpty) ours(p),
  ];
  return parts.length > 1 && !parts.contains(null)
      ? {for (final p in parts) p!}.toList()
      : [typed];
}

/// One of our own areas when the typed name is one, with its usual nights.
TripArea knownArea(WidgetRef ref, String name, String country) =>
    (ref.read(areasProvider(country)).asData?.value ?? const <TripArea>[])
        .where((k) => k.name.toLowerCase() == name.toLowerCase())
        .firstOrNull
        ?.copyWith(country: country) ??
    TripArea(name: name, country: country);

/// Where the trip goes: one or more countries, then the places in order. A
/// place tapped again later comes back later in the trip.
class WherePicker extends ConsumerStatefulWidget {
  const WherePicker({super.key, required this.onDone, this.been = false});
  final VoidCallback onDone;

  /// It is about a trip they made already.
  final bool been;

  @override
  ConsumerState<WherePicker> createState() => _WherePickerState();
}

class _WherePickerState extends ConsumerState<WherePicker> {
  bool _adding = false;

  /// Read fresh, so two quick taps both count.
  Answers get _a => ref.read(newTripProvider);
  void _set(Answers a) => ref.read(newTripProvider.notifier).set(a);

  void _addCountries(List<String> names) {
    final now = _a.countries;
    final fresh = names.where((n) => !now.contains(n)).toList();
    if (now.length + fresh.length > maxTripCountries) {
      return hueToast(context, 'Up to $maxTripCountries countries a trip');
    }
    setState(() => _adding = false);
    if (fresh.isEmpty) return;
    _countries([...now, ...fresh]);
  }

  void _countries(List<String> all) {
    final a = _a;
    final first = all.firstOrNull ?? '';
    _set(
      a.copyWith(
        destination: first,
        more: all.skip(1).toList(),
        areas: _startAwake([
          for (final p in a.areas)
            if (all.contains(p.country)) p,
        ]),
        // The way there belongs to the first country: no driving abroad.
        getting: first == a.destination ? null : a.getting.copyWith(mode: ''),
      ),
    );
  }

  void _places(List<TripArea> areas) =>
      _set(_a.copyWith(areas: _startAwake(areas)));

  /// The first place has a night, and the way to it from home is asked under
  /// Getting there.
  List<TripArea> _startAwake(List<TripArea> areas) => [
    for (final (i, p) in areas.indexed)
      i == 0 ? p.copyWith(stay: p.stay == 0 ? 1 : null, overnight: false) : p,
  ];

  void _tap(TripArea area) {
    final areas = _a.areas;
    final last = areas.lastOrNull;
    // Tapped twice in a row: they changed their mind.
    if (last != null &&
        last.name == area.name &&
        last.country == area.country) {
      return _places([...areas]..removeLast());
    }
    if (areas.length >= maxTripPlaces) {
      return hueToast(context, 'Up to $maxTripPlaces places a trip');
    }
    _places([...areas, area]);
  }

  void _addOwn(String name, String country) {
    final area = knownArea(ref, name, country);
    final last = _a.areas.lastOrNull;
    if (last?.name != area.name || last?.country != country) _tap(area);
  }

  void _change(int at, TripArea Function(TripArea) to) =>
      _places([for (final (i, p) in _a.areas.indexed) i == at ? to(p) : p]);

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(newTripProvider);
    if (a.destination.isEmpty) {
      return CountryPicker(taken: const [], onPick: _addCountries);
    }
    final many = a.more.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final c in a.countries)
              _CountryChip(
                name: c,
                onRemove: () =>
                    _countries(a.countries.where((x) => x != c).toList()),
              ),
            if (!_adding && a.countries.length < maxTripCountries)
              TextButton.icon(
                onPressed: () => setState(() => _adding = true),
                style: TextButton.styleFrom(
                  foregroundColor: Hue.link,
                  minimumSize: const Size(0, 44),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(
                  'Add a country',
                  style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
                ),
              ),
          ],
        ),
        if (_adding) ...[
          const SizedBox(height: 12),
          CountryPicker(taken: a.countries, onPick: _addCountries),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() => _adding = false),
              child: Text(
                'Cancel',
                style: Hue.body(13, weight: FontWeight.w700, color: Hue.link),
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          a.areas.length < 2
              ? widget.been
                    ? 'Tap the places you went to.'
                    : 'Tap the places you want to visit.'
              : widget.been
              ? 'Went back to a place later? Tap it again.'
              : 'Going back to a place later? Tap it again.',
          style: Hue.body(13, color: Hue.ink2, height: 1.4),
        ),
        for (final c in a.countries)
          CountryAreas(country: c, titled: many, picked: a.areas, onTap: _tap),
        const SizedBox(height: 10),
        OwnPlace(countries: a.countries, onAdd: _addOwn),
        HueFold(
          open: a.areas.isNotEmpty,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 18),
              Text('YOUR ROUTE', style: Hue.label()),
              if (a.areas.length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    widget.been
                        ? 'You visited them in this order. Drag to change it.'
                        : 'You visit them in this order. Drag to change it.',
                    style: Hue.body(13, color: Hue.ink2, height: 1.4),
                  ),
                ),
              const SizedBox(height: 10),
              _route(a),
            ],
          ),
        ),
        const SizedBox(height: 12),
        HueButton(
          a.areas.isNotEmpty
              ? 'Done'
              : widget.been
              ? 'Add the places later'
              : 'Not sure yet, suggest places',
          secondary: a.areas.isEmpty,
          onPressed: widget.onDone,
        ),
      ],
    );
  }

  Widget _route(Answers a) {
    // What they set stays on screen, even before every night has a place.
    final open = a.placeless;
    final mine = [
      for (final s in a.route)
        if (s.place != s.country || !open.contains(s.country)) s,
    ];
    final stops = [
      for (final (i, s) in mine.indexed)
        s.copyWith(nights: a.areas[i].stay ?? s.nights),
    ];
    final total = nightsOf(stops);
    final spare = a.datesReady ? a.spareNights : 0;
    final short = a.datesProblem.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RouteList(
          stops: stops,
          canAdd: total < Answers.maxDays - 1,
          onMove: (from, to) {
            final next = [..._a.areas];
            next.insert(to, next.removeAt(from));
            _places(next);
          },
          onNights: (i, n) => _change(
            i,
            (p) => p.copyWith(stay: n, overnight: n == 0 ? false : null),
          ),
          onOvernight: (i) =>
              _change(i, (p) => p.copyWith(overnight: !p.overnight)),
          onRemove: (i) => _places([..._a.areas]..removeAt(i)),
        ),
        Text(
          short
              ? a.datesProblem
              : open.isNotEmpty
              ? 'No place in ${joinNames(open)} yet. Tap one above, or we pick for you.'
              : spare > 0
              ? '$spare ${spare == 1 ? 'night is' : 'nights are'} still free. We spread ${spare == 1 ? 'it' : 'them'} over your places.'
              : '$total ${total == 1 ? 'night' : 'nights'}, so ${total + 1} days.${a.datesReady ? '' : ' You pick your dates next.'}',
          style: Hue.body(13, color: short ? Hue.warn : Hue.muted, height: 1.4),
        ),
      ],
    );
  }
}

/// Our countries to tap, or any other place to type. Several can be typed at
/// once.
class CountryPicker extends ConsumerStatefulWidget {
  const CountryPicker({super.key, required this.taken, required this.onPick});

  /// Already on the trip.
  final List<String> taken;
  final ValueChanged<List<String>> onPick;

  @override
  ConsumerState<CountryPicker> createState() => _CountryPickerState();
}

class _CountryPickerState extends ConsumerState<CountryPicker> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _type() {
    final list =
        ref.read(destinationsProvider).asData?.value ??
        const <DestinationPreset>[];
    final names = splitPlaces(_name.text, [for (final p in list) p.name]);
    if (names.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onPick(names);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ref
          .watch(destinationsProvider)
          .when(
            loading: () => const HueLoading(height: 120),
            error: (e, _) => HueError(
              error: e,
              onRetry: () => ref.invalidate(destinationsProvider),
            ),
            data: (list) {
              final rest = [
                for (final p in list)
                  if (!widget.taken.contains(p.name)) p,
              ];
              return SizedBox(
                height: 120,
                child: ListView.separated(
                  // Runs to the edge of the card, not of its padding.
                  clipBehavior: Clip.none,
                  scrollDirection: Axis.horizontal,
                  itemCount: rest.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, i) => SizedBox(
                    width: 132,
                    child: _DestTile(
                      preset: rest[i],
                      onTap: () => widget.onPick([rest[i].name]),
                    ),
                  ),
                ),
              );
            },
          ),
      const SizedBox(height: 14),
      TextField(
        controller: _name,
        maxLength: 80,
        textInputAction: TextInputAction.done,
        textCapitalization: TextCapitalization.words,
        onSubmitted: (_) => _type(),
        style: Hue.body(14),
        decoration:
            tripInput(
              widget.taken.isEmpty
                  ? 'Or type it: Korea, Hong Kong'
                  : 'Or type a country',
            ).copyWith(
              suffixIcon: IconButton(
                tooltip: 'Use this place',
                icon: Icon(Icons.arrow_forward_rounded, color: Hue.link),
                onPressed: _type,
              ),
            ),
      ),
    ],
  );
}

/// Any town, city or island. On a trip to several countries they say which
/// one it is in.
class OwnPlace extends StatefulWidget {
  const OwnPlace({super.key, required this.countries, required this.onAdd});
  final List<String> countries;
  final void Function(String name, String country) onAdd;

  @override
  State<OwnPlace> createState() => _OwnPlaceState();
}

class _OwnPlaceState extends State<OwnPlace> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _add(String country) {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(_name.clear);
    widget.onAdd(name, country);
  }

  @override
  Widget build(BuildContext context) {
    final many = widget.countries.length > 1;
    final name = _name.text.trim();
    void one() => _add(widget.countries.firstOrNull ?? '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          maxLength: 80,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => many ? null : one(),
          style: Hue.body(14),
          decoration: tripInput('Somewhere else? Type it here').copyWith(
            suffixIcon: many
                ? null
                : IconButton(
                    tooltip: 'Add this place',
                    icon: Icon(Icons.add_rounded, color: Hue.link),
                    onPressed: one,
                  ),
          ),
        ),
        if (many && name.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'Which country is $name in?',
            style: Hue.body(13, color: Hue.ink2),
          ),
          const SizedBox(height: 8),
          HueChipWrap(
            options: widget.countries,
            isSelected: (_) => false,
            onTap: _add,
          ),
        ],
      ],
    );
  }
}

/// The known places of one country, with a tick on those that are chosen. The
/// order is only in the route below them.
class CountryAreas extends ConsumerWidget {
  const CountryAreas({
    super.key,
    required this.country,
    required this.titled,
    required this.picked,
    required this.onTap,
  });
  final String country;
  final bool titled;
  final List<TripArea> picked;
  final ValueChanged<TripArea> onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final areas = ref.watch(areasProvider(country));
    final known = [
      for (final k in areas.asData?.value ?? const <TripArea>[])
        k.copyWith(country: country),
    ];
    final own = <String, TripArea>{
      for (final p in picked)
        if (p.country == country && !known.any((k) => k.name == p.name))
          p.name: TripArea(name: p.name, country: country),
    }.values;
    int times(TripArea a) => picked
        .where((p) => p.name == a.name && p.country == country)
        .length;
    String label(TripArea a) => switch (times(a)) {
      0 || 1 => a.name,
      2 => '${a.name}, twice',
      final n => '${a.name}, $n times',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (titled)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(country, style: Hue.body(14, weight: FontWeight.w700)),
          ),
        const SizedBox(height: 8),
        if (areas.isLoading)
          const HueLoading(height: 96)
        else if (known.isEmpty && own.isEmpty)
          Text(
            'Type the places you want below, or let Niya suggest them.',
            style: Hue.body(13, color: Hue.muted),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in [...known, ...own])
                Tooltip(
                  message: a.sub.isEmpty ? a.name : a.sub,
                  child: HueChip(
                    label(a),
                    tick: true,
                    selected: times(a) > 0,
                    onTap: () => onTap(a),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _CountryChip extends StatelessWidget {
  const _CountryChip({required this.name, required this.onRemove});
  final String name;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Container(
    height: 44,
    padding: const EdgeInsets.only(left: 14),
    decoration: BoxDecoration(
      color: Hue.mint,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Hue.body(14, weight: FontWeight.w700, color: Hue.green),
          ),
        ),
        IconButton(
          tooltip: 'Remove $name',
          onPressed: onRemove,
          icon: Icon(Icons.close_rounded, size: 16, color: Hue.green),
        ),
      ],
    ),
  );
}

class _DestTile extends StatelessWidget {
  const _DestTile({required this.preset, required this.onTap});
  final DestinationPreset preset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: preset.name,
    excludeSemantics: true,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Material(
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              StockArt(preset.cover),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.center,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xAA12232A)],
                  ),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 8,
                child: Text(
                  preset.name,
                  style: Hue.display(17, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
