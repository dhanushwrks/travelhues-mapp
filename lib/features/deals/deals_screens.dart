import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/env.dart';
import '../../core/theme.dart';
import '../../shared/content_repository.dart';
import '../../shared/models/person.dart';

final dealsProvider = FutureProvider.autoDispose<List<FlightDeal>>((ref) {
  return ref.watch(contentRepositoryProvider).loadFlightDeals(limit: 40);
});

final dealProvider =
    FutureProvider.autoDispose.family<FlightDeal?, String>((ref, id) {
  return ref.watch(contentRepositoryProvider).loadFlightDeal(id);
});

class DealsScreen extends ConsumerWidget {
  const DealsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(dealsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Flight deals')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(apiErrorMessage(e))),
        data: (deals) {
          if (deals.isEmpty) {
            return const Center(
              child: Text(
                'No flight deals right now.',
                style: TextStyle(color: ThColors.muted),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(dealsProvider),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: deals.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final deal = deals[index];
                return InkWell(
                  onTap: () => context.push('/deals/${deal.id}'),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: ThColors.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: ThColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${deal.originIata} → ${deal.destinationIata}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          deal.headline.isNotEmpty
                              ? deal.headline
                              : deal.destinationCity,
                          style: const TextStyle(color: ThColors.muted),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Text(
                              '₹${deal.priceInr}',
                              style: const TextStyle(
                                color: ThColors.primary,
                                fontWeight: FontWeight.w700,
                                fontSize: 18,
                              ),
                            ),
                            if (deal.offerPercent > 0) ...[
                              const SizedBox(width: 8),
                              Text(
                                '${deal.offerPercent}% off',
                                style: const TextStyle(
                                  color: ThColors.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            const Spacer(),
                            Text(
                              deal.travelMonthLabel,
                              style: const TextStyle(
                                color: ThColors.muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class DealDetailScreen extends ConsumerWidget {
  const DealDetailScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(dealProvider(id));
    return Scaffold(
      appBar: AppBar(title: const Text('Deal')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(apiErrorMessage(e))),
        data: (deal) {
          if (deal == null) {
            return const Center(child: Text('Deal not found'));
          }
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                deal.headline.isNotEmpty
                    ? deal.headline
                    : '${deal.originIata} → ${deal.destinationIata}',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              if (deal.subtitle.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(deal.subtitle, style: const TextStyle(color: ThColors.muted)),
              ],
              const SizedBox(height: 20),
              _row('Route', '${deal.originIata} → ${deal.destinationIata}'),
              _row('City', deal.destinationCity),
              _row('Airline', deal.airlineName),
              _row('Cabin', deal.cabinClass),
              _row('Stops', deal.stopsLabel),
              _row('Baggage', deal.baggageSummary),
              _row('Travel', deal.travelMonthLabel),
              _row('Depart', deal.departureDate),
              if (deal.returnDate.isNotEmpty) _row('Return', deal.returnDate),
              const SizedBox(height: 8),
              Text(
                '₹${deal.priceInr}',
                style: const TextStyle(
                  color: ThColors.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 28,
                ),
              ),
              if (deal.listPriceInr > deal.priceInr)
                Text(
                  '₹${deal.listPriceInr}',
                  style: const TextStyle(
                    decoration: TextDecoration.lineThrough,
                    color: ThColors.muted,
                  ),
                ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () async {
                  await ref.read(contentRepositoryProvider).trackFlightDealEvent(
                        deal.id,
                        'book_click',
                      );
                  final bookUrl = Uri.parse(
                    '${AppEnv.apiBaseUrl}/r/flight-deals/${deal.id}/book',
                  );
                  await launchUrl(bookUrl, mode: LaunchMode.externalApplication);
                },
                child: const Text('Book deal'),
              ),
              if (deal.storySlug.isNotEmpty) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () {
                    final creator = deal.storyCreatorUsername.isNotEmpty
                        ? deal.storyCreatorUsername
                        : 'story';
                    context.push('/stories/$creator/${deal.storySlug}');
                  },
                  child: const Text('View linked story'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _row(String label, String value) {
    if (value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(label, style: const TextStyle(color: ThColors.muted)),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}
