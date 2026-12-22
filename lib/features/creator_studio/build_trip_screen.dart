import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import 'studio_api.dart';

class _Stop {
  _Stop(this.place, this.nights, this.options);
  final String place;
  int nights;
  final List<Json> options;
  String pick = 'a';
  String url = '';

  Json get option => options.firstWhere(
    (o) => o.s('pick') == pick,
    orElse: () => options.first,
  );
  String get stayName =>
      pick == 'own' ? 'Your linked stay in $place' : option.s('name');
}

class _Day {
  _Day(this.place, this.stay);
  final String place;
  final String stay;
  final List<Json> items = [];
}

/// Build a trip: basics, stays, days, publish.
class BuildTripScreen extends ConsumerStatefulWidget {
  const BuildTripScreen({super.key});

  @override
  ConsumerState<BuildTripScreen> createState() => _BuildTripScreenState();
}

class _BuildTripScreenState extends ConsumerState<BuildTripScreen> {
  int step = 0;
  Json? preset;
  final _title = TextEditingController();
  String who = 'Couples';
  String mood = 'Food';
  final Set<String> styles = {'Food'};
  List<_Stop> stops = [];
  List<_Day> days = [];
  int day = 0;
  int price = 499;
  int freeDays = 2;
  bool busy = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _pickPreset(Json p) {
    setState(() {
      preset = p;
      stops = [
        for (final s in p.l('stops'))
          _Stop(s.s('place'), s.i('nights'), s.l('options')),
      ];
      if (_title.text.trim().isEmpty || _title.text.startsWith('My ')) {
        _title.text =
            'My ${stops.fold<int>(0, (a, s) => a + s.nights)} days in ${p.s('name')}';
      }
      days = [];
    });
  }

  /// One day per night, in stop order. Kept items survive a nights change
  /// when the day still exists.
  void _rebuildDays() {
    final next = <_Day>[];
    for (final s in stops) {
      for (var n = 0; n < s.nights; n++) {
        next.add(_Day(s.place, s.stayName));
      }
    }
    for (var i = 0; i < next.length && i < days.length; i++) {
      if (days[i].place == next[i].place) next[i].items.addAll(days[i].items);
    }
    days = next;
    if (day >= days.length) day = 0;
  }

  int get _nights => stops.fold(0, (a, s) => a + s.nights);

  bool get _canNext => switch (step) {
    0 => preset != null && _title.text.trim().isNotEmpty,
    1 =>
      _nights > 0 &&
          stops.every(
            (s) =>
                s.pick != 'own' ||
                s.nights == 0 ||
                Uri.tryParse(s.url)?.hasScheme == true,
          ),
    _ => true,
  };

  Future<void> _save(String status) async {
    setState(() => busy = true);
    try {
      final body = <String, dynamic>{
        'title': _title.text.trim(),
        'country': preset!.s('name'),
        'cover': preset!.s('cover'),
        'mood': mood,
        'who': who,
        'styles': styles.toList(),
        'price': price,
        'freeDays': freeDays,
        'status': status,
        'stops': [
          for (final s in stops)
            {
              'place': s.place,
              'nights': s.nights,
              'stayName': s.stayName,
              'stayPick': s.pick,
              if (s.pick == 'own') 'affiliateUrl': s.url.trim(),
              'nightly': s.pick == 'own' ? 0 : s.option.d('nightly'),
            },
        ],
        'days': [
          for (final d in days)
            {
              'title': d.items.isEmpty ? d.place : d.items.first.s('name'),
              'sub': 'Stay: ${d.stay}',
              'place': d.place,
              'stay': d.stay,
              'items': d.items,
            },
        ],
        'reels': [
          for (final d in days)
            ...d.items
                .where((i) => i.s('kind') == 'Reel')
                .map((i) => i.s('name')),
        ],
      };
      final trip = await ref.read(studioApiProvider).createTrip(body);
      ref.invalidate(studioTripsProvider);
      ref.invalidate(studioSummaryProvider);
      if (mounted) {
        hueToast(context, status == 'live' ? 'Published' : 'Saved as a draft');
        context.pushReplacement('/creator/trips/${trip.s('id')}');
      }
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final presets = ref.watch(studioPresetsProvider);
    return HuePage(
      back: true,
      onBack: () => step == 0 ? context.pop() : setState(() => step--),
      title: const [
        'Build a trip',
        'Where they stay',
        'Day by day',
        'Price and publish',
      ][step],
      sub: preset == null
          ? 'Travellers book through your links. You earn on each.'
          : '${preset!.s('name')} · $_nights nights',
      footer: step == 3
          ? Row(
              children: [
                Expanded(
                  child: HueButton(
                    'Save draft',
                    secondary: true,
                    onPressed: busy ? null : () => _save('draft'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: HueButton(
                    'Publish',
                    busy: busy,
                    onPressed: () => _save('live'),
                  ),
                ),
              ],
            )
          : HueButton(
              'Next',
              onPressed: _canNext
                  ? () => setState(() {
                      if (step == 1) _rebuildDays();
                      step++;
                    })
                  : null,
            ),
      children: [
        HueStepper(
          steps: const ['Basics', 'Stays', 'Days', 'Publish'],
          current: step,
        ),
        if (step == 0) ...[
          Text('PLACE', style: Hue.label()),
          presets.when(
            loading: () => const HueLoading(height: 60),
            error: (e, _) => HueError(
              error: e,
              onRetry: () => ref.invalidate(studioPresetsProvider),
            ),
            data: (list) => HueChipWrap(
              options: [for (final p in list) p.s('name')],
              isSelected: (n) => preset?.s('name') == n,
              onTap: (n) =>
                  _pickPreset(list.firstWhere((p) => p.s('name') == n)),
            ),
          ),
          if (preset != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(height: 140, child: StockArt(preset!.s('cover'))),
            ),
          Text('TRIP NAME', style: Hue.label()),
          TextField(
            controller: _title,
            onChanged: (_) => setState(() {}),
            maxLength: 120,
            style: Hue.body(15),
            decoration: InputDecoration(
              hintText: 'Slow week in Vietnam',
              filled: true,
              fillColor: Hue.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: Hue.line),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: Hue.line),
              ),
            ),
          ),
          Text('WHO IT IS FOR', style: Hue.label()),
          HueChipWrap(
            options: const ['Couples', 'Families', 'Friends', 'Solo'],
            isSelected: (v) => v == who,
            onTap: (v) => setState(() => who = v),
          ),
          Text('MOOD', style: Hue.label()),
          HueChipWrap(
            options: const [
              'Beaches',
              'Food',
              'Culture',
              'Mountains',
              'Nature',
            ],
            isSelected: (v) => v == mood,
            onTap: (v) => setState(() => mood = v),
          ),
          Text('STYLE', style: Hue.label()),
          HueChipWrap(
            options: const ['Food', 'Nature', 'Slow', 'Budget', 'Splurge'],
            isSelected: styles.contains,
            onTap: (v) => setState(
              () => styles.contains(v) ? styles.remove(v) : styles.add(v),
            ),
          ),
        ],
        if (step == 1)
          for (final s in stops)
            HueCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(s.place, style: Hue.display(19))),
                      HueCounter(
                        text: s.nights == 0
                            ? 'Skip'
                            : '${s.nights} ${s.nights == 1 ? 'night' : 'nights'}',
                        lessLabel: 'Fewer nights in ${s.place}',
                        moreLabel: 'More nights in ${s.place}',
                        onLess: s.nights > 0
                            ? () => setState(() => s.nights--)
                            : null,
                        onMore: s.nights < 5
                            ? () => setState(() => s.nights++)
                            : null,
                      ),
                    ],
                  ),
                  if (s.nights > 0) ...[
                    const SizedBox(height: 8),
                    for (final o in s.options)
                      RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        value: o.s('pick'),
                        groupValue: s.pick,
                        activeColor: Hue.ink,
                        onChanged: (v) => setState(() => s.pick = v ?? 'a'),
                        title: Text(
                          o.s('name'),
                          style: Hue.body(14, weight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          o.s('pick') == 'own'
                              ? 'Paste your own booking or affiliate link'
                              : '${o.s('partner')} · ${formatInr(o.d('nightly'))} a night · you earn ${o.d('share').toStringAsFixed(0)}%',
                          style: Hue.body(12, color: Hue.muted),
                        ),
                      ),
                    if (s.pick == 'own')
                      TextField(
                        onChanged: (v) => setState(() => s.url = v),
                        keyboardType: TextInputType.url,
                        style: Hue.body(14),
                        decoration: InputDecoration(
                          hintText: 'https://',
                          filled: true,
                          fillColor: Hue.ground,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(color: Hue.line),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
        if (step == 2 && days.isNotEmpty) ...[
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: days.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => HueChip(
                'Day ${i + 1}',
                selected: day == i,
                onTap: () => setState(() => day = i),
              ),
            ),
          ),
          HueCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Day ${day + 1} · ${days[day].place}',
                  style: Hue.display(20),
                ),
                Text(
                  'Stay: ${days[day].stay}',
                  style: Hue.body(12, color: Hue.muted),
                ),
                const SizedBox(height: 8),
                if (days[day].items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      'Add places, food, activities and tips.',
                      style: Hue.body(13, color: Hue.muted),
                    ),
                  ),
                for (var i = 0; i < days[day].items.length; i++)
                  Container(
                    decoration: BoxDecoration(
                      border: i == 0
                          ? null
                          : const Border(top: BorderSide(color: Hue.hair)),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        KindMark(days[day].items[i].s('kind'), size: 36),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                days[day].items[i].s('name'),
                                style: Hue.body(14, weight: FontWeight.w700),
                              ),
                              if (days[day].items[i].s('sub').isNotEmpty)
                                Text(
                                  days[day].items[i].s('sub'),
                                  style: Hue.body(12, color: Hue.muted),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove ${days[day].items[i].s('name')}',
                          onPressed: () =>
                              setState(() => days[day].items.removeAt(i)),
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: Hue.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                HueButton(
                  'Add to day ${day + 1}',
                  secondary: true,
                  icon: Icons.add_rounded,
                  onPressed: () => _addSheet(days[day]),
                ),
              ],
            ),
          ),
        ],
        if (step == 3) ..._publish(),
      ],
    );
  }

  List<Widget> _publish() {
    final items = [for (final d in days) ...d.items];
    final own = stops.where((s) => s.nights > 0 && s.pick == 'own').length;
    final linked = stops.where((s) => s.nights > 0).length;
    return [
      HueCard(
        child: Column(
          children: [
            for (final r in [
              (
                'Stays linked',
                '$linked',
                own > 0 ? '$own your own links' : 'partner links',
              ),
              (
                'Bookable activities',
                '${items.where((i) => i.s('kind') == 'Activity').length}',
                'you earn 7 to 8%',
              ),
              (
                'Things to buy',
                '${items.where((i) => i.s('kind') == 'Buy').length}',
                'you earn 5 to 12%',
              ),
              (
                'Reels',
                '${items.where((i) => i.s('kind') == 'Reel').length}',
                'shown on the days',
              ),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        r.$1,
                        style: Hue.body(14, weight: FontWeight.w600),
                      ),
                    ),
                    Text(r.$2, style: Hue.body(14, weight: FontWeight.w700)),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 120,
                      child: Text(
                        r.$3,
                        textAlign: TextAlign.right,
                        style: Hue.body(11, color: Hue.muted),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      Text('PRICE', style: Hue.label()),
      HueChipWrap(
        options: const ['Free', '₹299', '₹499', '₹699'],
        isSelected: (v) => v == (price == 0 ? 'Free' : '₹$price'),
        onTap: (v) =>
            setState(() => price = v == 'Free' ? 0 : int.parse(v.substring(1))),
      ),
      Text('FREE DAYS TO PREVIEW', style: Hue.label()),
      HueSegment(
        options: const ['1', '2', '3'],
        value: '$freeDays',
        onChanged: (v) => setState(() => freeDays = int.parse(v)),
      ),
      HueCard(
        color: Hue.mint,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('YOU EARN', style: Hue.label(color: Hue.green)),
            const SizedBox(height: 4),
            Text(
              price == 0
                  ? 'Bookings and product links only'
                  : '${formatInr(price * 0.8)} on each unlock',
              style: Hue.display(20, color: Hue.green),
            ),
            Text(
              '80% of the price, plus partner commission on every booking through your links.',
              style: Hue.body(12, color: Hue.green),
            ),
          ],
        ),
      ),
    ];
  }

  Future<void> _addSheet(_Day d) async {
    var tab = 'Places';
    final text = TextEditingController();
    await showHueSheet<void>(
      context,
      title: 'Add to the day',
      sub: d.place,
      builder: (sheetContext, setSheet) {
        final catalog = ref.watch(studioCatalogProvider(d.place));
        void add(Json item) {
          setState(() => d.items.add(item));
          Navigator.of(sheetContext).pop();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final t in const [
                    'Places',
                    'Food',
                    'Activities',
                    'Things to buy',
                    'Reels',
                    'Tip',
                  ]) ...[
                    HueChip(
                      t,
                      selected: tab == t,
                      onTap: () => setSheet(() {
                        tab = t;
                        text.clear();
                      }),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (tab == 'Reels' || tab == 'Tip') ...[
              TextField(
                controller: text,
                maxLines: tab == 'Tip' ? 3 : 1,
                keyboardType: tab == 'Reels'
                    ? TextInputType.url
                    : TextInputType.text,
                style: Hue.body(14),
                decoration: InputDecoration(
                  hintText: tab == 'Reels'
                      ? 'Link to your reel'
                      : 'Go early, it gets busy by 10',
                  filled: true,
                  fillColor: Hue.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Hue.line),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              HueButton(
                tab == 'Reels' ? 'Add reel' : 'Add tip',
                onPressed: () {
                  final v = text.text.trim();
                  if (v.isEmpty) return;
                  add({
                    'name': v,
                    'sub': tab == 'Reels' ? 'Your reel' : '',
                    'kind': tab == 'Reels' ? 'Reel' : 'Tip',
                  });
                },
              ),
            ] else
              catalog.when(
                loading: () => const HueLoading(height: 120),
                error: (e, _) => HueError(
                  error: e,
                  onRetry: () => ref.invalidate(studioCatalogProvider),
                ),
                data: (c) => Column(
                  children: [
                    for (final row in c.l(tab))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: KindMark(row.s('kind'), size: 36),
                        title: Text(
                          row.s('name'),
                          style: Hue.body(14, weight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          row.s('sub'),
                          style: Hue.body(12, color: Hue.muted),
                        ),
                        trailing: const Icon(
                          Icons.add_circle_outline_rounded,
                          color: Hue.green,
                        ),
                        onTap: () => add({
                          'name': row.s('name'),
                          'sub': row.s('sub'),
                          'kind': row.s('kind'),
                        }),
                      ),
                    Text(
                      'Sample partner rates.',
                      style: Hue.body(11, color: Hue.muted),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
    text.dispose();
  }
}
