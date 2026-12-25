import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import 'service_forms.dart' show hueInput;
import 'studio_api.dart';
import 'studio_videos.dart' show TripVideos;
import 'trip_notes.dart';

const _prices = ['Free', '₹299', '₹499', '₹699'];
const _whos = ['Couples', 'Families', 'Friends', 'Solo'];
const _moods = ['Beaches', 'Food', 'Culture', 'Mountains', 'Nature'];

/// `/creator/trips/:id/publish`: the last step of building a trip. The days
/// are done in the planner; here it gets its name and price and goes live.
class PublishTripScreen extends ConsumerStatefulWidget {
  const PublishTripScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<PublishTripScreen> createState() => _PublishTripScreenState();
}

class _PublishTripScreenState extends ConsumerState<PublishTripScreen> {
  final _title = TextEditingController();

  /// One of their own pictures. Empty: as it is.
  String cover = '';
  String who = '';
  String mood = '';
  int price = 0;
  int freeDays = 2;
  bool _ready = false;

  /// '' idle, else the status being saved.
  String _busy = '';

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _fill(Json t) {
    if (_ready) return;
    _ready = true;
    _title.text = t.s('title');
    who = t.s('who');
    mood = t.s('mood');
    price = t.d('price').round();
    freeDays = t.i('freeDays').clamp(1, 3);
  }

  Future<void> _save(String status) async {
    FocusScope.of(context).unfocus();
    if (_title.text.trim().isEmpty) {
      return hueToast(context, 'Give the trip a name');
    }
    setState(() => _busy = status);
    try {
      await ref.read(studioApiProvider).publishTrip(widget.id, {
        'title': _title.text.trim(),
        'who': who,
        'mood': mood,
        'price': price,
        'freeDays': freeDays,
        'status': status,
        if (cover.isNotEmpty) 'cover': cover,
      });
      refreshStudioTrips(ref);
      if (!mounted) return;
      hueToast(
        context,
        status == 'live' ? 'It is on your page now' : 'Saved as a draft',
      );
      context.pushReplacement('/creator/trips/${widget.id}');
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(studioTripProvider(widget.id));
    final t = trip.asData?.value;
    if (t == null) {
      return HuePage(
        back: true,
        title: 'Publish',
        children: [
          if (trip.hasError)
            HueError(
              error: trip.error!,
              onRetry: () => ref.invalidate(studioTripProvider(widget.id)),
            )
          else
            const HueLoading(height: 260),
        ],
      );
    }
    _fill(t);
    final live = t.s('status') == 'live';
    final pictures = t.strs('pictures');
    final empty = t.l('days').where((d) => d.l('items').isEmpty).length;
    // Never promise money that cannot come in yet.
    final paid =
        ref.watch(studioSetupProvider).asData?.value.b('paymentsOpen') ?? true;
    return HuePage(
      back: true,
      title: live ? 'Publish changes' : 'Publish',
      sub: '${t.l('days').length} days · ${t.strs('places').join(', ')}',
      footer: Row(
        children: [
          if (!live) ...[
            Expanded(
              child: HueButton(
                'Save draft',
                secondary: true,
                busy: _busy == 'draft',
                onPressed: _busy.isEmpty ? () => _save('draft') : null,
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            flex: 2,
            child: HueButton(
              live ? 'Publish changes' : 'Publish',
              busy: _busy == 'live',
              onPressed: _busy.isEmpty ? () => _save('live') : null,
            ),
          ),
        ],
      ),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: SizedBox(
            height: 160,
            child: StockArt(cover.isEmpty ? t.s('cover') : cover),
          ),
        ),
        if (pictures.isNotEmpty) ...[
          Text('COVER', style: Hue.label()),
          SizedBox(
            height: 64,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final (i, url) in pictures.indexed)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Semantics(
                      button: true,
                      selected: url == (cover.isEmpty ? t.s('cover') : cover),
                      label: 'Cover ${i + 1}',
                      child: InkWell(
                        onTap: () => setState(() => cover = url),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          width: 88,
                          clipBehavior: Clip.antiAlias,
                          foregroundDecoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              width:
                                  url == (cover.isEmpty ? t.s('cover') : cover)
                                  ? 3
                                  : 1,
                              color:
                                  url == (cover.isEmpty ? t.s('cover') : cover)
                                  ? Hue.brand
                                  : Hue.line,
                            ),
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: StockArt(url),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        TextField(
          key: const ValueKey('trip-name'),
          controller: _title,
          maxLength: 120,
          textCapitalization: TextCapitalization.sentences,
          style: Hue.body(16, weight: FontWeight.w600),
          decoration: hueInput('Slow week in Krabi', label: 'Trip name'),
        ),
        if (empty > 0)
          HueCard(
            color: Hue.blush,
            child: Text(
              empty == 1
                  ? 'One day has nothing on it yet. Travellers see it as a free day.'
                  : '$empty days have nothing on them yet. Travellers see them as free days.',
              style: Hue.body(13, color: Hue.rust, height: 1.4),
            ),
          ),
        Text('PRICE', style: Hue.label()),
        HueChipWrap(
          options: [
            ..._prices,
            if (!_prices.contains(_name(price))) _name(price),
          ],
          isSelected: (v) => v == _name(price),
          onTap: (v) => setState(
            () => price = v == 'Free' ? 0 : int.parse(v.substring(1)),
          ),
        ),
        if (price > 0) ...[
          Text('FREE DAYS TO PREVIEW', style: Hue.label()),
          HueSegment(
            options: const ['1', '2', '3'],
            value: '$freeDays',
            onChanged: (v) => setState(() => freeDays = int.parse(v)),
          ),
        ],
        HueCard(
          color: Hue.mint,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                price == 0
                    ? 'Everyone can use it for free'
                    : 'You get ${formatInr(price * 0.8)} each time someone unlocks it',
                style: Hue.body(15, weight: FontWeight.w700, color: Hue.green),
              ),
              if (price > 0 && !paid) ...[
                const SizedBox(height: 4),
                Text(
                  'Payments are not open yet. Until then nobody can unlock a trip with a price.',
                  style: Hue.body(13, color: Hue.green, height: 1.4),
                ),
              ],
            ],
          ),
        ),
        Text('WHO IT IS FOR', style: Hue.label()),
        HueChipWrap(
          options: _whos,
          isSelected: (v) => v == who,
          onTap: (v) => setState(() => who = v),
        ),
        Text('MOOD', style: Hue.label()),
        HueChipWrap(
          options: _moods,
          isSelected: (v) => v == mood,
          onTap: (v) => setState(() => mood = v == mood ? '' : v),
        ),
        TripVideos(tripId: widget.id),
        StudioNotes(trip: t),
        Text(
          t.m('tally').i('bookLinks') == 0
              ? 'Your own booking links and photos go on each stay and activity, in the days of the trip.'
              : 'Travellers see your own booking link on ${t.m('tally').i('bookLinks')} ${t.m('tally').i('bookLinks') == 1 ? 'place' : 'places'} of this trip.',
          style: Hue.body(13, color: Hue.muted, height: 1.45),
        ),
      ],
    );
  }

  static String _name(int price) => price == 0 ? 'Free' : '₹$price';
}
