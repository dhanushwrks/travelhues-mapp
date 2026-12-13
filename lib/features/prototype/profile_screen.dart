import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/mock/prototype_controller.dart';

const passportCountries = ['India', 'UAE', 'UK', 'USA', 'Singapore'];

class PrototypeProfileScreen extends ConsumerWidget {
  const PrototypeProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(prototypeControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: ThColors.card,
              borderRadius: BorderRadius.circular(ThRadius.md),
              border: Border.all(color: ThColors.hair),
            ),
            child: Row(
              children: [
                const CircleAvatar(radius: 28, backgroundColor: ThColors.foreground, child: Text('D', style: TextStyle(color: ThColors.white))),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Dhanush Works', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                    Text(state.plus ? 'TravelHues Plus' : 'Free plan', style: const TextStyle(color: ThColors.muted)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(state.plus ? 'Plus · unlimited reels' : '${state.freeReelsLeft} of 3 free reels left', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: ThColors.card,
              borderRadius: BorderRadius.circular(ThRadius.md),
              border: Border.all(color: ThColors.hair),
            ),
            child: Column(
              children: [
                _row('Home airport', state.homeAirport),
                _passport(context, ref, state.passport),
                _row('Default budget', formatInr(state.budgetInr)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => context.push('/account/home'),
            child: const Text('Full account'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => context.push('/account/edit'),
            child: const Text('Edit profile'),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Text(label, style: const TextStyle(color: ThColors.muted)),
          const Spacer(),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _passport(BuildContext context, WidgetRef ref, String current) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          const Text('Passport country', style: TextStyle(color: ThColors.muted)),
          const Spacer(),
          DropdownButton<String>(
            value: current,
            items: [
              for (final country in passportCountries) DropdownMenuItem(value: country, child: Text(country)),
            ],
            onChanged: (value) {
              if (value != null) ref.read(prototypeControllerProvider.notifier).setPassport(value);
            },
          ),
        ],
      ),
    );
  }
}
