import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_looks.dart';

/// Auto, light or dark, for the whole app. Works at once and stays on this
/// phone.
class LooksCard extends ConsumerWidget {
  const LooksCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final looks = ref.watch(looksProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Appearance', style: Hue.body(15, weight: FontWeight.w700)),
        const SizedBox(height: 8),
        HueCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HueSegment(
                options: [for (final l in Looks.values) l.label],
                value: looks.label,
                onChanged: (label) => ref
                    .read(looksProvider.notifier)
                    .choose(Looks.values.firstWhere((l) => l.label == label)),
              ),
              const SizedBox(height: 10),
              Text(switch (looks) {
                Looks.auto => 'Light or dark, as your phone is set',
                Looks.light => 'Always light',
                Looks.dark => 'Always dark',
              }, style: Hue.body(13, color: Hue.muted)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Beside Settings on Me: a moon to go dark, a sun to go light, in one tap.
/// Following the phone again is on the message after it, and in Settings.
class LooksButton extends ConsumerWidget {
  const LooksButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(looksProvider);
    final dark = Hue.dark;
    return AnimatedSwitcher(
      duration: HueMotion.of(context),
      transitionBuilder: (child, on) => FadeTransition(
        opacity: on,
        child: RotationTransition(
          turns: Tween(begin: 0.75, end: 1.0).animate(on),
          child: child,
        ),
      ),
      child: HueRoundButton(
        key: ValueKey(dark),
        icon: dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        label: dark ? 'Switch to light' : 'Switch to dark',
        onTap: () {
          HapticFeedback.selectionClick();
          final looks = ref.read(looksProvider.notifier);
          looks.choose(dark ? Looks.light : Looks.dark);
          hueToast(
            context,
            dark ? 'Light from now on' : 'Dark from now on',
            action: 'Same as phone',
            onAction: () => looks.choose(Looks.auto),
          );
        },
      ),
    );
  }
}
