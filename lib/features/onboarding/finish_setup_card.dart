import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../account/account_screen.dart' show meProvider;
import 'traveler_welcome_screen.dart' show stillToTell;

/// Whether they put the card away on this phone. True while we do not know.
final setupCardAwayProvider = AsyncNotifierProvider<SetupCardAway, bool>(
  SetupCardAway.new,
);

class SetupCardAway extends AsyncNotifier<bool> {
  String get _key =>
      'travelhues.setup.away.${ref.read(sessionProvider).value?.username ?? ''}';

  @override
  Future<bool> build() async {
    ref.watch(sessionProvider.select((s) => s.value?.username));
    try {
      return await ref.read(secureStorageProvider).read(key: _key) == '1';
    } catch (_) {
      return true;
    }
  }

  Future<void> putAway() async {
    state = const AsyncData(true);
    try {
      await ref.read(secureStorageProvider).write(key: _key, value: '1');
    } catch (_) {
      // It comes back the next time the app starts.
    }
  }
}

/// On Home for a traveler who skipped some of the first questions.
class FinishSetupCard extends ConsumerWidget {
  const FinishSetupCard({super.key});

  static List<String> _missing(WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final me = ref.watch(meProvider).asData?.value;
    if (session?.role != SessionRole.traveler || me == null) return const [];
    return stillToTell(me);
  }

  static bool shows(WidgetRef ref) =>
      ref.watch(setupCardAwayProvider).asData?.value == false &&
      _missing(ref).isNotEmpty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final missing = _missing(ref);
    final all = switch (missing) {
      [final a, final b, final c] => '$a, $b and $c',
      [final a, final b] => '$a and $b',
      _ => missing.join(),
    };
    return HueCard(
      color: Hue.blush,
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      onTap: () => context.push('/welcome'),
      child: Row(
        children: [
          Icon(Icons.checklist_rounded, color: Hue.rust),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Finish setting up',
                  style: Hue.body(15, weight: FontWeight.w700, color: Hue.rust),
                ),
                const SizedBox(height: 2),
                Text(
                  'Still to add: your $all.',
                  style: Hue.body(13, color: Hue.rust, height: 1.4),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Not now',
            onPressed: () =>
                ref.read(setupCardAwayProvider.notifier).putAway(),
            icon: Icon(Icons.close_rounded, size: 20, color: Hue.rust),
          ),
        ],
      ),
    );
  }
}
