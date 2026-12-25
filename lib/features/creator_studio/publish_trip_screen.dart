import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import 'promo_group_screen.dart' show promoLink;
import 'service_forms.dart' show hueInput;
import 'studio_api.dart';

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

  /// Their own link for each place they sleep.
  final _links = <String, TextEditingController>{};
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
    for (final c in _links.values) {
      c.dispose();
    }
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
    for (final s in t.l('stops')) {
      if (s.i('nights') < 1) continue;
      _links.putIfAbsent(
        s.s('place'),
        () => TextEditingController(text: s.s('affiliateUrl')),
      );
    }
  }

  Future<void> _save(String status) async {
    FocusScope.of(context).unfocus();
    if (_title.text.trim().isEmpty) {
      return hueToast(context, 'Give the trip a name');
    }
    for (final e in _links.entries) {
      if (e.value.text.trim().isNotEmpty && promoLink(e.value.text).isEmpty) {
        return hueToast(context, 'Check the link for ${e.key}');
      }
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
        'stays': [
          for (final e in _links.entries)
            {'place': e.key, 'url': promoLink(e.value.text)},
        ],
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
          child: SizedBox(height: 140, child: StockArt(t.s('cover'))),
        ),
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
        if (_links.isNotEmpty) ...[
          Text('YOUR OWN STAY LINKS, IF YOU HAVE ANY', style: Hue.label()),
          for (final e in _links.entries)
            TextField(
              controller: e.value,
              keyboardType: TextInputType.url,
              autocorrect: false,
              style: Hue.body(14),
              decoration: hueInput('https://', label: 'Stay in ${e.key}'),
            ),
        ],
      ],
    );
  }

  static String _name(int price) => price == 0 ? 'Free' : '₹$price';
}
