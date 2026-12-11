import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/mock/prototype_controller.dart';
import '../../data/mock/prototype_models.dart';
import 'pay_sheet.dart';

/// Creator and itinerary feed from the prototype. Search still opens /search.
class PrototypeExploreScreen extends ConsumerWidget {
  const PrototypeExploreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(prototypeCatalogProvider);
    final unlocked = ref.watch(prototypeControllerProvider.select((state) => state.unlocked));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              readOnly: true,
              onTap: () => context.go('/search'),
              decoration: const InputDecoration(
                hintText: 'Search places, creators, itineraries',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Text('Creators for Japan (sample)', style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 10),
          for (final creator in catalog.creators()) ...[
            _CreatorCard(creator: creator),
            for (final itinerary in creator.itineraries)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _ItineraryCard(
                  creator: creator,
                  itinerary: itinerary,
                  unlocked: unlocked.contains(itinerary.id),
                  onOpen: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ItineraryPreviewPage(creator: creator, itinerary: itinerary),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _CreatorCard extends StatelessWidget {
  const _CreatorCard({required this.creator});

  final MockCreator creator;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: ThColors.foreground,
            child: Text(creator.name.characters.first, style: const TextStyle(color: ThColors.white)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(creator.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${creator.handle} · ${creator.followers} followers', style: const TextStyle(color: ThColors.muted, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ItineraryCard extends StatelessWidget {
  const _ItineraryCard({
    required this.creator,
    required this.itinerary,
    required this.unlocked,
    required this.onOpen,
  });

  final MockCreator creator;
  final MockItinerary itinerary;
  final bool unlocked;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final price = unlocked
        ? 'Unlocked'
        : itinerary.free
            ? 'Free'
            : formatInr(itinerary.priceInr);
    return Material(
      color: ThColors.card,
      borderRadius: BorderRadius.circular(ThRadius.md),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(ThRadius.md),
        child: Container(
          constraints: const BoxConstraints(minHeight: ThSpace.minTarget),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(ThRadius.md),
            border: Border.all(color: ThColors.hair),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(itinerary.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                  Text(price, style: TextStyle(fontWeight: FontWeight.w700, color: itinerary.free || unlocked ? ThColors.success : ThColors.foreground)),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${creator.name} · ${itinerary.destination} · ${itinerary.days} days · ${itinerary.places} places',
                style: const TextStyle(color: ThColors.muted, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ItineraryPreviewPage extends ConsumerWidget {
  const ItineraryPreviewPage({super.key, required this.creator, required this.itinerary});

  final MockCreator creator;
  final MockItinerary itinerary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unlocked = ref.watch(prototypeControllerProvider.select((state) => state.unlocked.contains(itinerary.id)));
    final open = unlocked || itinerary.free;
    return Scaffold(
      appBar: AppBar(title: Text(itinerary.title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text('${creator.name} · ${itinerary.days} days · ${itinerary.places} places', style: const TextStyle(color: ThColors.muted)),
          const SizedBox(height: 12),
          for (var i = 0; i < itinerary.preview.length; i++)
            _PreviewDay(index: i, day: itinerary.preview[i], locked: !open && i >= 2),
          const SizedBox(height: 12),
          if (open)
            const Text('Unlocked · the full sample plan is open.', style: TextStyle(color: ThColors.success, fontWeight: FontWeight.w700))
          else if (!itinerary.free)
            FilledButton(
              onPressed: () => showMockPaySheet(
                context,
                ref,
                title: '${itinerary.title} by ${creator.name}',
                amountInr: itinerary.priceInr,
                onPaid: () => ref.read(prototypeControllerProvider.notifier).unlock(itinerary.id),
              ),
              child: Text('Unlock for ${formatInr(itinerary.priceInr)}'),
            )
          else
            FilledButton(
              onPressed: () => ref.read(prototypeControllerProvider.notifier).unlock(itinerary.id),
              child: const Text('Unlock free'),
            ),
        ],
      ),
    );
  }
}

class _PreviewDay extends StatelessWidget {
  const _PreviewDay({required this.index, required this.day, required this.locked});

  final int index;
  final ({String title, List<String> stops}) day;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ThColors.card,
        borderRadius: BorderRadius.circular(ThRadius.md),
        border: Border.all(color: ThColors.hair),
      ),
      child: Stack(
        children: [
          Opacity(
            opacity: locked ? 0.25 : 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Day ${index + 1} · ${day.title}', style: const TextStyle(fontWeight: FontWeight.w700)),
                for (final stop in day.stops) Text('• $stop'),
              ],
            ),
          ),
          if (locked)
            const Positioned.fill(
              child: Center(child: Text('Unlock to see this day', style: TextStyle(fontWeight: FontWeight.w700))),
            ),
        ],
      ),
    );
  }
}
