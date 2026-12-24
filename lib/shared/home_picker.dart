import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/account/account_kit.dart' show HueGroup, HueRow;
import '../features/onboarding/waitlist_screen.dart' show allCountriesProvider;
import '../features/planner/travel_booking.dart' show tripInput;
import 'hue/hue_kit.dart';
import 'towns.dart';
import 'where.dart';

/// Where someone lives and the airport they fly from.
typedef Home = ({String city, String airport});

const noHome = (city: '', airport: '');

/// Any town: from where the phone is, or typed. Its airports come with it.
class HomePicker extends ConsumerStatefulWidget {
  const HomePicker({super.key, required this.value, required this.onChanged});
  final Home value;
  final ValueChanged<Home> onChanged;

  @override
  ConsumerState<HomePicker> createState() => _HomePickerState();
}

class _HomePickerState extends ConsumerState<HomePicker> {
  final _text = TextEditingController();
  Town? _town;
  var _looking = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// The town they picked before, or the one they are in if the phone may
  /// already say so.
  Future<void> _start() async {
    try {
      final towns = await ref.read(townsProvider.future);
      if (!mounted) return;
      if (widget.value.city.isNotEmpty) {
        final known = towns.named(widget.value.city);
        if (known != null) setState(() => _town = known);
        return;
      }
      final where = ref.read(whereProvider);
      if (where != null && widget.value.airport.isEmpty) {
        final town = towns.near(where);
        if (town != null) _pick(town, towns);
      }
    } catch (_) {
      // They can type it; that says what is wrong.
    }
  }

  void _pick(Town town, Towns towns) {
    FocusManager.instance.primaryFocus?.unfocus();
    _text.clear();
    setState(() => _town = town);
    widget.onChanged((
      city: town.name,
      airport: towns.airportsOf(town).firstOrNull?.airport.code ?? '',
    ));
  }

  Future<void> _here() async {
    if (_looking) return;
    setState(() => _looking = true);
    try {
      if (ref.read(whereProvider) == null && !await askWhere(context, ref)) {
        return;
      }
      final towns = await ref.read(townsProvider.future);
      if (!mounted) return;
      final where = ref.read(whereProvider);
      final town = where == null ? null : towns.near(where);
      town == null
          ? hueToast(context, 'We know no town near you. Type yours below.')
          : _pick(town, towns);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => _looking = false);
    }
  }

  void _clear() {
    setState(() => _town = null);
    widget.onChanged(noHome);
  }

  @override
  Widget build(BuildContext context) {
    final towns = ref.watch(townsProvider);
    final list = towns.asData?.value;
    final town = _town;
    if (town != null && list != null) return _chosen(town, list);
    final countries = {
      for (final c in ref.watch(allCountriesProvider).asData?.value ?? const [])
        c.code.toUpperCase(): c.name,
    };
    final found = list?.search(_text.text) ?? const <Town>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueButton(
          'Use my location',
          icon: Icons.near_me_outlined,
          secondary: true,
          busy: _looking,
          onPressed: _here,
        ),
        const SizedBox(height: 8),
        Text(
          'Your phone finds the town. We only save its name and the airport.',
          textAlign: TextAlign.center,
          style: Hue.body(13, color: Hue.muted, height: 1.4),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _text,
          onChanged: (_) => setState(() {}),
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.search,
          autocorrect: false,
          onSubmitted: (_) {
            if (list != null && found.isNotEmpty) _pick(found.first, list);
          },
          style: Hue.body(16),
          decoration: tripInput(
            'Any city or town',
            label: 'Or type your city',
            prefix: const Icon(Icons.search_rounded),
          ),
        ),
        if (towns.hasError) ...[
          const SizedBox(height: 12),
          HueError(
            error: towns.error!,
            onRetry: () => ref.invalidate(townsProvider),
          ),
        ],
        if (found.isNotEmpty) ...[
          const SizedBox(height: 10),
          HueGroup(
            children: [
              for (final t in found)
                HueRow(
                  icon: Icons.location_city_outlined,
                  title: t.name,
                  sub: countries[t.country] ?? t.country,
                  value: list!.airportsOf(t, most: 1).first.airport.code,
                  onTap: () => _pick(t, list),
                ),
            ],
          ),
        ] else if (list != null && _text.text.trim().length > 2) ...[
          const SizedBox(height: 12),
          Text(
            'We do not know that one. Try a larger town nearby.',
            style: Hue.body(14, color: Hue.ink2),
          ),
        ],
        const SizedBox(height: 14),
        Text(
          'Towns from GeoNames, airports from airport-data-js, CC BY 4.0',
          style: Hue.body(12, color: Hue.muted),
        ),
      ],
    );
  }

  Widget _chosen(Town town, Towns towns) {
    final near = towns.airportsOf(town);
    // One they chose before stays, even when it is far away.
    final kept = near.any((n) => n.airport.code == widget.value.airport)
        ? null
        : towns.airport(widget.value.airport);
    final all = [
      if (kept != null)
        (
          airport: kept,
          km: town.at.kmTo(kept.at.lat, kept.at.lng).round(),
        ),
      ...near,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueCard(
          child: Row(
            children: [
              Icon(Icons.home_outlined, color: Hue.link),
              const SizedBox(width: 14),
              Expanded(child: Text(town.name, style: Hue.display(22))),
              TextButton(
                onPressed: _clear,
                child: Text(
                  'Change',
                  style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          all.length == 1 ? 'Your airport' : 'Which airport do you use?',
          style: Hue.body(15, weight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        for (final n in all)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _AirportTile(
              near: n,
              selected: n.airport.code == widget.value.airport,
              onTap: () => widget.onChanged((
                city: town.name,
                airport: n.airport.code,
              )),
            ),
          ),
      ],
    );
  }
}

class _AirportTile extends StatelessWidget {
  const _AirportTile({
    required this.near,
    required this.selected,
    required this.onTap,
  });
  final AirportNear near;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: '${near.airport.code}, ${near.airport.name}, ${near.km} kilometres',
    excludeSemantics: true,
    onTap: onTap,
    child: HuePress.around(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: HueMotion.of(context),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? Hue.brandSoft : Hue.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? Hue.brand : Hue.line,
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 54),
                child: Text(near.airport.code, style: Hue.display(22)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      near.airport.name,
                      style: Hue.body(14, weight: FontWeight.w600),
                    ),
                    Text(
                      'About ${near.km} km away',
                      style: Hue.body(13, color: Hue.muted),
                    ),
                  ],
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_circle_rounded,
                  size: 20,
                  color: Hue.brand,
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
