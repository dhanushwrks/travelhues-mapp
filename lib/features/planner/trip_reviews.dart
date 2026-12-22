import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import 'creator_card.dart' show RatingLine;
import 'planner_models.dart';
import 'planner_repository.dart';
import 'travel_booking.dart' show tripInput;
import 'traveler_tabs.dart' show homeCreatorsProvider;

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Asked for again after signing in or out: who may review depends on it.
final tripReviewsProvider = FutureProvider.autoDispose
    .family<TripReviewList, String>((ref, id) {
      ref.watch(sessionProvider.select((s) => s.value?.username));
      return ref.watch(plannerRepositoryProvider).tripReviews(id);
    });

/// What travelers said of a creator's trip, and saying it yourself once you
/// have planned with it. Nothing is made up: no reviews says so.
class TripReviews extends ConsumerWidget {
  const TripReviews({super.key, required this.id});
  final String id;

  static const _shown = 3;

  void _changed(WidgetRef ref) {
    ref.invalidate(tripReviewsProvider(id));
    // The averages on the trip and creator cards.
    ref.invalidate(templateProvider(id));
    ref.invalidate(homeCreatorsProvider);
  }

  Future<void> _write(
    BuildContext context,
    WidgetRef ref,
    TripReview? mine,
  ) async {
    final said = await showHueSheet<String>(
      context,
      title: mine == null ? 'How was this plan?' : 'Your review',
      sub: 'Other travellers see your name and what you write.',
      builder: (_, _) => _Write(id: id, mine: mine),
    );
    if (said == null || !context.mounted) return;
    _changed(ref);
    hueToast(context, said);
  }

  void _all(BuildContext context, TripReviewList list) => showHueSheet<void>(
    context,
    title: 'Reviews',
    builder: (_, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (final r in list.items) _Review(review: r)],
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(tripReviewsProvider(id)).asData?.value;
    // The trip matters more than its reviews: no error here if they fail.
    if (list == null) return const SizedBox.shrink();
    return HueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Reviews', style: Hue.display(19))),
              RatingLine(rating: list.rating, reviews: list.reviews),
            ],
          ),
          if (list.items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                list.canReview
                    ? 'You planned with this trip. Be the first to say how it was.'
                    : 'Travellers who plan with this trip can review it.',
                style: Hue.body(13, color: Hue.muted, height: 1.4),
              ),
            ),
          for (final r in list.items.take(_shown)) _Review(review: r),
          if (list.items.length > _shown)
            TextButton(
              onPressed: () => _all(context, list),
              child: Text(
                'See all ${list.items.length}',
                style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
              ),
            ),
          if (list.canReview) ...[
            const SizedBox(height: 12),
            HueButton(
              list.mine == null ? 'Write a review' : 'Change your review',
              secondary: true,
              onPressed: () => _write(context, ref, list.mine),
            ),
          ],
        ],
      ),
    );
  }
}

class _Review extends StatelessWidget {
  const _Review({required this.review});
  final TripReview review;

  @override
  Widget build(BuildContext context) {
    final when = DateTime.tryParse(review.createdAt)?.toLocal();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HueAvatar(name: review.by, image: review.avatarUrl, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(review.by, style: Hue.body(14, weight: FontWeight.w700)),
                Row(
                  children: [
                    _Stars(rating: review.rating),
                    if (when != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        '${_months[when.month - 1]} ${when.year}',
                        style: Hue.body(12, color: Hue.muted),
                      ),
                    ],
                  ],
                ),
                if (review.text.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    review.text,
                    style: Hue.body(14, color: Hue.ink2, height: 1.45),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.rating});
  final int rating;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$rating of 5 stars',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var n = 1; n <= 5; n++)
          Icon(
            n <= rating ? Icons.star_rounded : Icons.star_outline_rounded,
            size: 15,
            color: Hue.brand,
          ),
      ],
    ),
  );
}

class _Write extends ConsumerStatefulWidget {
  const _Write({required this.id, required this.mine});
  final String id;
  final TripReview? mine;

  @override
  ConsumerState<_Write> createState() => _WriteState();
}

class _WriteState extends ConsumerState<_Write> {
  late int _rating = widget.mine?.rating ?? 0;
  late final _text = TextEditingController(text: widget.mine?.text);
  bool _busy = false;
  bool _removing = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send({bool remove = false}) async {
    if (_busy || _removing) return;
    setState(() => remove ? _removing = true : _busy = true);
    final repo = ref.read(plannerRepositoryProvider);
    try {
      remove
          ? await repo.removeTripReview(widget.id)
          : await repo.reviewTrip(widget.id, _rating, _text.text.trim());
      if (!mounted) return;
      Navigator.of(context)
          .pop(remove ? 'Review removed' : 'Thank you. Your review is up');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = _removing = false);
      hueToast(context, hueError(e));
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var n = 1; n <= 5; n++)
            IconButton(
              tooltip: n == 1 ? '1 star' : '$n stars',
              isSelected: n <= _rating,
              onPressed: () => setState(() => _rating = n),
              icon: Icon(
                n <= _rating ? Icons.star_rounded : Icons.star_outline_rounded,
                size: 36,
                color: Hue.brand,
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _text,
        maxLines: 4,
        maxLength: 600,
        textCapitalization: TextCapitalization.sentences,
        style: Hue.body(14),
        decoration: tripInput(
          'The ferry day is long, the food stops are great',
          label: 'What should others know? (optional)',
        ),
      ),
      const SizedBox(height: 14),
      HueButton(
        'Save review',
        busy: _busy,
        onPressed: _rating == 0 ? null : _send,
      ),
      if (widget.mine != null)
        TextButton(
          onPressed: _removing ? null : () => _send(remove: true),
          child: Text(
            'Remove my review',
            style: Hue.body(14, weight: FontWeight.w700, color: Hue.rust),
          ),
        ),
    ],
  );
}
