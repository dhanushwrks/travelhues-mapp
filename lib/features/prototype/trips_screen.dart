import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/mock/prototype_controller.dart';
import '../../data/mock/prototype_models.dart';

class PrototypeTripsScreen extends ConsumerWidget {
  const PrototypeTripsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(prototypeControllerProvider);
    final cost = summarizeTrip(state.days);
    return Scaffold(
      appBar: AppBar(title: const Text('Trips')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          const Text('Sample trip plus any plans you already keep in Travelhues.', style: TextStyle(color: ThColors.muted)),
          const SizedBox(height: 12),
          Material(
            color: ThColors.card,
            borderRadius: BorderRadius.circular(ThRadius.md),
            child: InkWell(
              onTap: () => context.push('/trip-demo'),
              borderRadius: BorderRadius.circular(ThRadius.md),
              child: Container(
                constraints: const BoxConstraints(minHeight: ThSpace.minTarget),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(ThRadius.md),
                  border: Border.all(color: ThColors.hair),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Japan trip', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                    const SizedBox(height: 4),
                    Text(
                      '12–20 Mar · 2 travellers · ${state.days.length} days',
                      style: const TextStyle(color: ThColors.muted),
                    ),
                    const SizedBox(height: 6),
                    Text('About ${formatInr(cost.total)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => context.push('/my-plans'),
            child: const Text('Plans already on this account'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => context.push('/plans/new'),
            child: const Text('New trip'),
          ),
        ],
      ),
    );
  }
}
