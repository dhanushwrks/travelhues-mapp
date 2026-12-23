import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import 'new_trip_screen.dart';
import 'nearby_rail.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart';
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

  Future<void> _use(TemplateDetail t) async {
    final answers = ref.read(newTripProvider);
    setState(() => busy = true);
    final id = await createPlan(
      context,
      ref,
      mode: 'creator',
      answers: answers.destination.trim().isEmpty
          ? answers.copyWith(destination: t.card.country)
          : answers,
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
                const Divider(color: Hue.hair, height: 20),
                _line('You pay', formatInr(t.card.price), strong: true),
              ],
            ),
          ),
          const SizedBox(height: 12),
          HueCard(
            color: Hue.hair,
            child: Row(
              children: [
                const Icon(Icons.qr_code_2_rounded, color: Hue.ink2),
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
          footer: open
              ? HueButton(
                  'Use this plan for my trip',
                  busy: busy,
                  onPressed: () => _use(t),
                )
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
                          : const HueBadge(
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
                    const Icon(Icons.chevron_right_rounded, color: Hue.muted),
                  ],
                ),
              ),
            if (c != null)
              TripReviews(key: const ValueKey('reviews'), id: t.card.id),
            Text('DAY BY DAY', style: Hue.label()),
            for (final day in t.days) _TemplateDayCard(day: day),
            if (!open)
              HueCard(
                color: Hue.ink,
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
                            const Icon(
                              Icons.check_rounded,
                              color: Hue.green,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                p,
                                style: Hue.body(13, color: Hue.link),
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

class _TemplateDayCard extends StatelessWidget {
  const _TemplateDayCard({required this.day});
  final TemplateDayView day;

  @override
  Widget build(BuildContext context) {
    return HueCard(
      color: day.locked ? Hue.hair : Hue.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: day.locked ? Hue.line : Hue.ink,
                  shape: BoxShape.circle,
                ),
                child: day.locked
                    ? const Icon(
                        Icons.lock_outline_rounded,
                        size: 16,
                        color: Hue.muted,
                      )
                    : Text(
                        '${day.n}',
                        style: Hue.body(
                          13,
                          weight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      day.locked
                          ? 'Day ${day.n} · ${day.title}'
                          : 'Day ${day.n} · ${day.title}',
                      style: Hue.body(
                        15,
                        weight: FontWeight.w700,
                        color: day.locked ? Hue.muted : Hue.ink,
                      ),
                    ),
                    if (day.sub.isNotEmpty)
                      Text(day.sub, style: Hue.body(12, color: Hue.muted)),
                  ],
                ),
              ),
            ],
          ),
          if (day.items.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final item in day.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    KindMark('${item['kind'] ?? 'Place'}', size: 34),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${item['name'] ?? ''}',
                            style: Hue.body(14, weight: FontWeight.w600),
                          ),
                          if ('${item['sub'] ?? ''}'.isNotEmpty)
                            Text(
                              '${item['sub']}',
                              style: Hue.body(12, color: Hue.muted),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
