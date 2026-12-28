import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/env.dart';
import '../../core/session.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/person.dart';
import '../account/account_kit.dart';
import '../account/account_screen.dart';
import '../account/switch_side.dart';

/// What a profile is still missing before the public page looks finished.
List<(String, bool)> creatorProfileChecklist(Person person) => [
  ('Profile photo', person.avatarUrl.isNotEmpty),
  ('Cover picture', person.coverUrl.isNotEmpty),
  ('Headline', person.headline.trim().isNotEmpty),
  ('About you', person.bio.trim().length >= 20),
  ('Countries you have been to', person.countriesTraveled.isNotEmpty),
  ('How you explore', person.hobbies.isNotEmpty),
  ('Introduction video', person.introVideoUrl.isNotEmpty),
  ('A link to your channel or site', person.socials.isNotEmpty),
];

String creatorPageUrl(String username) => '${AppEnv.webBaseUrl}/u/$username';

/// A creator's own page (`/creator-account`), from the person button on Home:
/// the public page and what it sells. The account itself is in Settings.
class CreatorAccountScreen extends ConsumerWidget {
  const CreatorAccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final me = ref.watch(meProvider);
    final person = me.value;
    final username = person == null || person.username.isEmpty
        ? session?.username ?? ''
        : person.username;
    return HuePage(
      back: true,
      onBack: () =>
          context.canPop() ? context.pop() : context.go('/storefront'),
      title: 'Profile',
      actions: [
        HueRoundButton(
          icon: Icons.settings_outlined,
          label: 'Settings',
          onTap: () => context.push('/account'),
        ),
      ],
      onRefresh: () async {
        ref.invalidate(meProvider);
        // What went wrong is shown on the page itself.
        await ref.read(meProvider.future).then((_) {}, onError: (_) {});
      },
      children: [
        if (person != null && session != null)
          ProfileCard(person: person, session: session)
        else if (me.isLoading)
          const HueLoading(height: 120)
        else if (me.hasError)
          HueError(error: me.error!, onRetry: () => ref.invalidate(meProvider))
        else
          const SignInAgain(next: '/creator-account'),
        const SwitchSide(to: SessionRole.traveler),
        if (person != null) ?_note(context, person),
        HueGroup(
          title: 'Your page',
          children: [
            if (username.isNotEmpty)
              HueRow(
                icon: Icons.storefront_outlined,
                title: 'See your page',
                sub: 'The way travellers see it',
                onTap: () => context.push('/u/$username'),
              ),
            if (username.isNotEmpty)
              HueRow(
                icon: Icons.ios_share_rounded,
                title: 'Share your page',
                sub: creatorPageUrl(username)
                    .replaceFirst(RegExp(r'^https?://'), ''),
                onTap: () => Share.share(
                  'Plan your next trip with mine on Travelhues: ${creatorPageUrl(username)}',
                ),
              ),
          ],
        ),
        HueGroup(
          title: 'What you offer',
          children: [
            HueRow(
              icon: Icons.sell_outlined,
              title: 'Services and prices',
              sub: 'Messages, calls and custom trips',
              onTap: () => context.push('/creator/services'),
            ),
            HueRow(
              icon: Icons.schedule_rounded,
              title: 'Call hours',
              sub: 'When you take calls, and time off',
              onTap: () => context.push('/creator/hours'),
            ),
          ],
        ),
        if (person != null) HowYouTravel(person: person),
      ],
    );
  }

  /// Hidden matters most; then whatever the public page still lacks.
  Widget? _note(BuildContext context, Person person) {
    if (person.hidden) {
      return HueNote(
        key: const ValueKey('note'),
        icon: Icons.visibility_off_outlined,
        title: 'Your page is hidden',
        sub: 'Travellers cannot find you. Tap to change it.',
        onTap: () => context.push('/account/settings'),
      );
    }
    final missing = [
      for (final (label, done) in creatorProfileChecklist(person))
        if (!done) label.toLowerCase(),
    ];
    if (missing.isEmpty) return null;
    return HueNote(
      key: const ValueKey('note'),
      icon: Icons.auto_awesome_outlined,
      title: 'Finish your page',
      sub: 'Still to add: ${missing.join(', ')}.',
      onTap: () => context.push('/account/edit'),
    );
  }
}
