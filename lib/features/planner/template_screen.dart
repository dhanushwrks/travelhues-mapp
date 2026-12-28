import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../reels/wishlist.dart';
import '../../shared/hue/hue_pickers.dart';
import 'creator_extras.dart';
import 'day_parts.dart';
import 'day_strip.dart';
import 'new_trip_screen.dart';
import 'nearby_rail.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart';
import 'saved_trips.dart';
import 'stop_photo.dart';
import 'travel_booking.dart' show signInFirst;
import 'trip_reviews.dart';

/// A creator or TravelHues trip: free days open, the rest behind an unlock.
class TemplateScreen extends ConsumerStatefulWidget {
  const TemplateScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<TemplateScreen> createState() => _TemplateScreenState();
}

class _TemplateScreenState extends ConsumerState<TemplateScreen> {
  bool busy = false;

  /// 0 is the overview.
  int day = 0;
  final _days = GlobalKey();

  /// The next day starts at its top, also from the end of a long one.
  void _go(int n) {
    setState(() => day = n);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = _days.currentContext;
      if (at == null || !at.mounted) return;
      Scrollable.ensureVisible(
        at,
        duration: HueMotion.of(at, HueMotion.soft),
        curve: HueMotion.curve,
      );
    });
  }

  Future<void> _use(TemplateDetail t) async {
    if (ref.read(sessionProvider).value == null) {
      signInFirst(context);
      return;
    }
    final answers = await showMakeYours(context, t, ref.read(newTripProvider));
    if (answers == null || !mounted) return;
    setState(() => busy = true);
    final id = await createPlan(
      context,
      ref,
      mode: 'creator',
      answers: answers,
      templateId: t.card.id,
    );
    if (!mounted) return;
    setState(() => busy = false);
    if (id != null && mounted) context.go('/trips/plan/$id');
  }

  Future<void> _unlock(TemplateDetail t) async {
    if (ref.read(sessionProvider).value == null) {
      context.push(
        '/login/user?next=${Uri.encodeComponent('/t/${widget.id}')}',
      );
      return;
    }
    final ok = await showHueSheet<bool>(
      context,
      title: 'Unlock ${t.card.title}',
      sub: 'One payment. The full plan stays yours, with updates.',
      builder: (sheetContext, setSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HueCard(
            child: Column(
              children: [
                _line('Trip plan', formatInr(t.card.price)),
                _line('Taxes', 'Included'),
                Divider(color: Hue.hair, height: 20),
                _line('You pay', formatInr(t.card.price), strong: true),
              ],
            ),
          ),
          const SizedBox(height: 12),
          HueCard(
            color: Hue.hair,
            child: Row(
              children: [
                Icon(Icons.qr_code_2_rounded, color: Hue.ink2),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Pay by UPI. This build uses a test payment and does not charge you.',
                    style: Hue.body(13, color: Hue.ink2),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _UnlockButton(
            onPay: () async {
              await ref.read(plannerRepositoryProvider).unlock(t.card.id);
              if (sheetContext.mounted) Navigator.of(sheetContext).pop(true);
            },
          ),
        ],
      ),
    );
    if (ok == true) {
      ref.invalidate(templateProvider(widget.id));
      if (mounted) hueToast(context, 'Unlocked. Every day is open now.');
    }
  }

  Widget _line(String a, String b, {bool strong = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            a,
            style: Hue.body(
              14,
              weight: strong ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
        Text(
          b,
          style: Hue.body(
            14,
            weight: strong ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(templateProvider(widget.id));
    return detail.when(
      loading: () => const HuePage(
        back: true,
        title: 'Loading trip',
        children: [HueLoading(height: 260)],
      ),
      error: (e, _) => HuePage(
        back: true,
        title: 'Trip',
        children: [
          HueError(
            error: e,
            onRetry: () => ref.invalidate(templateProvider(widget.id)),
          ),
        ],
      ),
      data: (t) {
        final c = t.card.creator;
        final open = t.unlocked || t.card.price == 0;
        return HuePage(
          back: true,
          title: t.card.title,
          sub: tripMeta(t.card),
          actions: [SaveTripHeart(t.card)],
          footer: open
              ? HueButton('Use this trip', busy: busy, onPressed: () => _use(t))
              : Row(
                  children: [
                    Expanded(
                      child: HueButton(
                        'Unlock for ${formatInr(t.card.price)}',
                        onPressed: () => _unlock(t),
                      ),
                    ),
                  ],
                ),
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                height: 200,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    StockArt(t.card.cover),
                    Positioned(
                      left: 12,
                      top: 12,
                      child: c != null
                          ? HueBadge(
                              'By ${c.displayName}',
                              bg: Hue.blush,
                              fg: Hue.rust,
                            )
                          : HueBadge(
                              'By TravelHues',
                              bg: Hue.mint,
                              fg: Hue.green,
                            ),
                    ),
                    Positioned(
                      right: 12,
                      top: 12,
                      child: HueBadge(priceText(t.card.price)),
                    ),
                  ],
                ),
              ),
            ),
            if (c != null)
              HueCard(
                padding: const EdgeInsets.all(12),
                onTap: () => context.push('/u/${c.username}'),
                child: Row(
                  children: [
                    HueAvatar(
                      name: c.displayName,
                      image: c.avatarUrl,
                      size: 44,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.displayName,
                            style: Hue.body(15, weight: FontWeight.w700),
                          ),
                          Text(
                            'Calls, DMs and custom plans',
                            style: Hue.body(12, color: Hue.muted),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: Hue.muted),
                  ],
                ),
              ),
            if (c != null)
              TripReviews(key: const ValueKey('reviews'), id: t.card.id),
            _TemplateDays(key: _days, detail: t, day: day, onDay: _go),
            if (t.stays.any((s) => s.photos.isNotEmpty || s.link != null))
              _Stays(t.stays, by: c?.displayName ?? ''),
            if (t.notes.isNotEmpty)
              TripNotes(
                tripId: t.card.id,
                by: c?.displayName ?? '',
                notes: t.notes,
              ),
            if (!open)
              HueCard(
                color: Hue.panel,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Day ${t.freeDays + 1} onwards unlock with the plan',
                      style: Hue.display(19, color: Colors.white),
                    ),
                    const SizedBox(height: 10),
                    for (final p in t.perks)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.check_rounded,
                              color: Hue.peach,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                p,
                                style: Hue.body(13, color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              )
            else
              HueCard(
                color: Hue.mint,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final p in t.perks)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.check_rounded,
                              color: Hue.green,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                p,
                                style: Hue.body(13, color: Hue.ink2),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HueSectionHeader('Book parts of it now'),
                const SizedBox(height: 10),
                PlacesToBook(
                  destination: t.card.country,
                  places: t.card.places,
                  surface: 'ready-made',
                  stays: (_) => true,
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _UnlockButton extends StatefulWidget {
  const _UnlockButton({required this.onPay});
  final Future<void> Function() onPay;

  @override
  State<_UnlockButton> createState() => _UnlockButtonState();
}

class _UnlockButtonState extends State<_UnlockButton> {
  bool busy = false;

  @override
  Widget build(BuildContext context) => HueButton(
    'Pay and unlock',
    busy: busy,
    onPressed: () async {
      setState(() => busy = true);
      try {
        await widget.onPay();
      } catch (e) {
        if (context.mounted) hueToast(context, hueError(e));
      } finally {
        if (mounted) setState(() => busy = false);
      }
    },
  );
}

/// The days as on the itinerary page: an overview, then one day at a time.
class _TemplateDays extends StatelessWidget {
  const _TemplateDays({
    super.key,
    required this.detail,
    required this.day,
    required this.onDay,
  });
  final TemplateDetail detail;
  final int day;
  final ValueChanged<int> onDay;

  @override
  Widget build(BuildContext context) {
    final days = detail.days;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The strip has the page's own margins inside it.
        SizedBox(
          height: 54,
          child: OverflowBox(
            maxWidth: MediaQuery.sizeOf(context).width,
            child: DayStrip(
              days: [for (final d in days) (date: '', spoken: d.title)],
              selected: day,
              onTap: onDay,
            ),
          ),
        ),
        const SizedBox(height: 16),
        HueSwap(
          id: day,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: day == 0 ? _overview(days) : _day(days, days[day - 1]),
          ),
        ),
      ],
    );
  }

  List<Widget> _overview(List<TemplateDayView> days) => [
    Text(
      days.length == 1 ? 'The day' : 'The ${days.length} days',
      style: Hue.display(24),
    ),
    const SizedBox(height: 6),
    for (final d in days)
      DayRow(
        n: d.n,
        title: d.title,
        sub: d.sub,
        locked: d.locked,
        asks: _asks(d),
        art: StockArt.guess(d.title) ?? detail.card.cover,
        onTap: () => onDay(d.n),
      ),
    PhotoCredits([for (final d in days) _asks(d)]),
  ];

  /// [own]: with the creator's picture, which is not part of what it is.
  PlaceAsk? _ask(Map<String, dynamic> item, {bool own = true}) {
    final kind = '${item['kind'] ?? ''}';
    final name = '${item['name'] ?? ''}';
    if (name.isEmpty ||
        !const {'Place', 'Sight', 'Activity', 'Food'}.contains(kind)) {
      return null;
    }
    // The towns of the trip, or a "Long Beach" could be any.
    final towns = detail.card.places.join(', ');
    return PlaceAsk(
      name: name,
      place: towns.length > 80 ? detail.card.places.first : towns,
      destination: detail.card.country,
      kind: kind,
      own: own && item['photos'] is List
          ? '${(item['photos'] as List).firstOrNull ?? ''}'
          : '',
      by: own ? detail.card.creator?.displayName ?? '' : '',
    );
  }

  List<PlaceAsk> _asks(TemplateDayView d) => [
    for (final i in d.items) ?_ask(i),
  ];

  List<Widget> _day(List<TemplateDayView> days, TemplateDayView d) => [
    DayHead(over: 'Day ${d.n} of ${days.length}', title: d.title),
    if (d.sub.isNotEmpty) ...[
      const SizedBox(height: 6),
      Text(d.sub, style: Hue.body(15, color: Hue.ink2, height: 1.45)),
    ],
    const SizedBox(height: 18),
    for (final (i, item) in d.items.indexed)
      TripStop(
        kind: '${item['kind'] ?? 'Place'}',
        title: '${item['name'] ?? ''}',
        time: '${item['time'] ?? ''}',
        text: '${item['sub'] ?? ''}',
        photo: _ask(item),
        link: CreatorLink.maybe(item['link']),
        wish: switch (_ask(item, own: false)) {
          final ask? => Wish.ask(ask),
          null => null,
        },
        last: i == d.items.length - 1,
      ),
    if (d.n < days.length)
      NextDay(n: d.n + 1, title: days[d.n].title, onTap: () => onDay(d.n + 1))
    else
      HueButton(
        'Back to the overview',
        secondary: true,
        onPressed: () => onDay(0),
      ),
  ];
}

/// Where the creator slept, with their pictures and links.
class _Stays extends StatelessWidget {
  const _Stays(this.stays, {required this.by});
  final List<TemplateStay> stays;
  final String by;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      HueSectionHeader(by.isEmpty ? 'Where to stay' : 'Where $by stayed'),
      const SizedBox(height: 10),
      for (final s in stays)
        if (s.photos.isNotEmpty || s.link != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: HueCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (s.photos.isNotEmpty) CreatorPhotos(s.photos, by: by),
                  Text(
                    s.name,
                    style: Hue.body(16, weight: FontWeight.w700, height: 1.3),
                  ),
                  Text(
                    '${s.nights} ${s.nights == 1 ? 'night' : 'nights'} in ${s.place}',
                    style: Hue.body(13, color: Hue.muted),
                  ),
                  if (s.link case final link?) ...[
                    const SizedBox(height: 12),
                    CreatorLinkButton(link),
                  ],
                ],
              ),
            ),
          ),
    ],
  );
}

const _whos = ['Solo', 'Couple', 'Friends', 'Family'];

/// Their dates and who is coming, before a ready-made trip becomes theirs.
/// Null: they changed their mind.
Future<Answers?> showMakeYours(
  BuildContext context,
  TemplateDetail t,
  Answers known,
) {
  var a = known.copyWith(destination: t.card.country);
  final days = t.days.length;
  return showHueSheet<Answers>(
    context,
    title: 'Make this trip yours',
    sub: '${t.card.title}, $days ${days == 1 ? 'day' : 'days'}',
    footer: (sheet) => HueButton(
      'Start with this trip',
      onPressed: () => Navigator.of(sheet).pop(a),
    ),
    builder: (sheet, setSheet) {
      final now = DateTime.now();
      final start = a.dateMode == 'specific' ? a.start : null;
      Future<void> pick() async {
        final date = await showHueDate(
          sheet,
          title: 'When do you leave?',
          sub: 'The $days days follow from it.',
          first: DateTime(now.year, now.month, now.day),
          last: DateTime(now.year + 2, now.month, now.day),
          value: start,
          span: days,
        );
        if (date == null) return;
        setSheet(
          () => a = a.copyWith(
            dateMode: 'specific',
            start: date,
            end: DateTime(date.year, date.month, date.day + days - 1),
          ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('When?', style: Hue.body(16, weight: FontWeight.w700)),
          const SizedBox(height: 10),
          HueChipWrap(
            options: [
              start == null
                  ? 'Pick a date'
                  : 'From ${start.day} ${_months[start.month - 1]}',
              'I do not know yet',
            ],
            isSelected: (o) =>
                o == 'I do not know yet' ? start == null : start != null,
            onTap: (o) => o == 'I do not know yet'
                ? setSheet(
                    () => a = a.copyWith(dateMode: 'flexible', days: days),
                  )
                : pick(),
          ),
          const SizedBox(height: 22),
          Text('Who is coming?', style: Hue.body(16, weight: FontWeight.w700)),
          const SizedBox(height: 10),
          HueChipWrap(
            options: _whos,
            isSelected: (o) => o == a.who,
            onTap: (o) => setSheet(() => a = a.copyWith(who: o)),
          ),
          if (a.countsPeople) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: Text('Adults', style: Hue.body(15))),
                HueCounter(
                  text: '${a.adults}',
                  lessLabel: 'Fewer adults',
                  moreLabel: 'More adults',
                  onLess: a.adults > 1 && a.adults > a.infants
                      ? () =>
                            setSheet(() => a = a.copyWith(adults: a.adults - 1))
                      : null,
                  onMore: a.travellers < Answers.maxPeople
                      ? () =>
                            setSheet(() => a = a.copyWith(adults: a.adults + 1))
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(child: Text('Children', style: Hue.body(15))),
                HueCounter(
                  text: '${a.children}',
                  lessLabel: 'Fewer children',
                  moreLabel: 'More children',
                  onLess: a.children > 0
                      ? () => setSheet(
                          () => a = a.copyWith(children: a.children - 1),
                        )
                      : null,
                  onMore: a.travellers < Answers.maxPeople
                      ? () => setSheet(
                          () => a = a.copyWith(children: a.children + 1),
                        )
                      : null,
                ),
              ],
            ),
          ],
          const SizedBox(height: 22),
          for (final (i, line) in const [
            (Icons.swap_vert_rounded, 'Move, swap or remove any stop'),
            (Icons.confirmation_number_outlined, 'Keep every booking with it'),
            (Icons.group_outlined, 'Share it with the people going'),
          ].indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(
              children: [
                Icon(line.$1, size: 20, color: Hue.link),
                const SizedBox(width: 12),
                Expanded(child: Text(line.$2, style: Hue.body(14))),
              ],
            ),
          ],
          const SizedBox(height: 8),
        ],
      );
    },
  );
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
