import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/mock/prototype_controller.dart';
import 'pay_sheet.dart';

/// Saved reels. Three are free; the fourth opens the Plus prompt.
class PrototypeSavedScreen extends ConsumerWidget {
  const PrototypeSavedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(prototypeControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Saved')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text('Reels you shared and places from them', style: const TextStyle(color: ThColors.muted)),
          const SizedBox(height: 12),
          _Counter(left: state.freeReelsLeft, plus: state.plus),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () {
              final ok = ref.read(prototypeControllerProvider.notifier).shareReel();
              if (!ok) _upgrade(context, ref);
            },
            icon: const Icon(Icons.ios_share_rounded),
            label: const Text('Share a reel (simulate)'),
          ),
          const SizedBox(height: 16),
          if (state.savedReels.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: ThColors.card,
                borderRadius: BorderRadius.circular(ThRadius.md),
                border: Border.all(color: ThColors.hair),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Share your first reel', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                  SizedBox(height: 6),
                  Text(
                    '1. Open a public travel reel. 2. Tap Share, then TravelHues. This button pretends you did.',
                    style: TextStyle(color: ThColors.muted),
                  ),
                ],
              ),
            )
          else
            for (final reel in state.savedReels)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: ThColors.card,
                  borderRadius: BorderRadius.circular(ThRadius.md),
                  border: Border.all(color: ThColors.hair),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(reel.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${reel.handle} · ${reel.places} places noted for the Japan trip', style: const TextStyle(color: ThColors.muted, fontSize: 13)),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  void _upgrade(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text("You've used your 3 free reels", style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            const SizedBox(height: 8),
            const Text('Upgrade to keep turning reels into places. Reels you already saved stay.'),
            const SizedBox(height: 12),
            const Text('TravelHues Plus · ₹199/month', style: TextStyle(fontWeight: FontWeight.w700)),
            const Text('Unlimited reel extractions. Sample price.', style: TextStyle(color: ThColors.muted)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () {
                Navigator.pop(sheetContext);
                showMockPaySheet(
                  context,
                  ref,
                  title: 'TravelHues Plus · 1 month',
                  amountInr: 199,
                  onPaid: () => ref.read(prototypeControllerProvider.notifier).upgrade(),
                );
              },
              child: Text('Upgrade for ${formatInr(199)}'),
            ),
            TextButton(onPressed: () => Navigator.pop(sheetContext), child: const Text('Not now')),
          ],
        ),
      ),
    );
  }
}

class _Counter extends StatelessWidget {
  const _Counter({required this.left, required this.plus});

  final int left;
  final bool plus;

  @override
  Widget build(BuildContext context) {
    final label = plus ? 'Plus · unlimited reels' : '$left of 3 free reels left';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: left == 0 && !plus ? ThColors.warningBackground : ThColors.card,
        borderRadius: BorderRadius.circular(ThRadius.md),
        border: Border.all(color: left == 0 && !plus ? ThColors.warning : ThColors.hair),
      ),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
    );
  }
}
