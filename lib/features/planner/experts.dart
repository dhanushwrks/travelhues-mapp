import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import '../creator_studio/service_forms.dart';
import 'planner_models.dart';
import 'planner_repository.dart';

/// Creators with a trip to a country who take questions, calls or requests.
/// Several countries are joined with "|", as they are one key.
final expertsProvider = FutureProvider.autoDispose.family<List<Expert>, String>(
  (ref, countries) async {
    final repo = ref.watch(plannerRepositoryProvider);
    final lists = await Future.wait([
      for (final c in countries.split('|').take(4))
        if (c.isNotEmpty) repo.experts(c),
    ]);
    final keep = ref.keepAlive();
    final timer = Timer(const Duration(minutes: 10), keep.close);
    ref.onDispose(timer.cancel);
    final seen = <String>{};
    return [
      for (final l in lists)
        for (final e in l)
          if (seen.add(e.username)) e,
    ];
  },
  retry: (_, _) => null,
);

String expertsKey(PlanSummary s) =>
    s.countries.isEmpty ? s.destination : s.countries.join('|');

/// "from ₹499" for the cheapest thing they do.
String expertFrom(Expert e) => e.services.isEmpty
    ? ''
    : 'from ${formatInr(e.services.map((s) => s.price).reduce((a, b) => a < b ? a : b))}';

/// People who have been there and can help, inside a trip. Nothing when there
/// is nobody.
class ExpertRail extends ConsumerWidget {
  const ExpertRail({super.key, required this.countries, required this.where});

  /// See [expertsKey].
  final String countries;

  /// "Thailand", for the title.
  final String where;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list =
        ref.watch(expertsProvider(countries)).asData?.value ?? const [];
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 32),
        Text('Ask someone who has been', style: Hue.display(19)),
        const SizedBox(height: 4),
        Text(
          'Creators who planned $where. Ask a question, book a call, or let them plan it for you.',
          style: Hue.body(14, color: Hue.muted, height: 1.45),
        ),
        const SizedBox(height: 14),
        for (final (i, e) in list.take(3).indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          ExpertCard(e),
        ],
        if (list.length > 3) ...[
          const SizedBox(height: 12),
          HueButton(
            'See all ${list.length}',
            secondary: true,
            onPressed: () => showExperts(context, countries, where),
          ),
        ],
      ],
    );
  }
}

/// All of them, from the menu of a trip.
Future<void> showExperts(
  BuildContext context,
  String countries,
  String where,
) => showHueSheet<void>(
  context,
  title: 'Ask someone who has been',
  sub: 'Creators who planned $where',
  builder: (_, _) => Consumer(
    builder: (context, ref, _) {
      final async = ref.watch(expertsProvider(countries));
      return async.when(
        loading: () => const HueLoading(height: 180),
        error: (e, _) => HueError(
          error: e,
          onRetry: () => ref.invalidate(expertsProvider(countries)),
        ),
        data: (list) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (list.isEmpty)
              Text(
                'No creator who planned $where takes questions yet.',
                style: Hue.body(14, color: Hue.ink2, height: 1.5),
              ),
            for (final (i, e) in list.indexed) ...[
              if (i > 0) const SizedBox(height: 12),
              ExpertCard(e, onOpen: () => Navigator.of(context).pop()),
            ],
          ],
        ),
      );
    },
  ),
);

class ExpertCard extends StatelessWidget {
  const ExpertCard(this.expert, {super.key, this.onOpen});
  final Expert expert;

  /// Before their page opens, such as closing the sheet this is in.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final e = expert;
    final been = e.places.take(3).join(', ');
    return HueCard(
      padding: const EdgeInsets.all(16),
      onTap: () {
        final router = GoRouter.of(context);
        onOpen?.call();
        router.push('/u/${e.username}');
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              HueAvatar(name: e.name, image: e.avatar, size: 48),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(16, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (e.reviews > 0) '★ ${e.rating} (${e.reviews})',
                        if (been.isNotEmpty) 'Planned $been',
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(13, color: Hue.muted, height: 1.35),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(expertFrom(e), style: Hue.body(13, weight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in e.services)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Hue.brandSoft,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        serviceInfo[s.kind]?.icon ?? Icons.forum_outlined,
                        size: 15,
                        color: Hue.link,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        serviceName(s.kind),
                        style: Hue.body(
                          12,
                          weight: FontWeight.w600,
                          color: Hue.link,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
