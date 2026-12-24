import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/person.dart';
import '../creator_studio/studio_api.dart';
import '../onboarding/onboarding_kit.dart';
import '../orders/order_labels.dart';
import '../orders/orders_repository.dart';
import '../planner/planner_models.dart';
import '../planner/planner_repository.dart';
import '../planner/planner_widgets.dart';
import '../planner/refer_sheet.dart';
import '../planner/travelers.dart';
import 'account_kit.dart';
import 'looks_card.dart';
import 'account_screen.dart';

/// Me (`/me`): who you are, what you kept, how you travel. The account itself
/// (email, password, sign out) is one step away in Settings.
class MeScreen extends ConsumerWidget {
  const MeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    if (session == null) return const _Guest();
    final me = ref.watch(meProvider);
    final person = me.value;
    final step = person == null ? null : _nextStep(context, ref, person);
    return HuePage(
      title: 'Me',
      actions: [
        HueRoundButton(
          icon: Icons.settings_outlined,
          label: 'Settings',
          onTap: () => context.push('/account'),
        ),
      ],
      onRefresh: () async {
        ref.invalidate(myOrdersProvider);
        ref.invalidate(boughtTripsProvider);
        ref.invalidate(travelersProvider);
        ref.invalidate(meProvider);
        // What went wrong is shown on the page itself.
        await ref.read(meProvider.future).then((_) {}, onError: (_) {});
      },
      children: [
        if (person != null)
          ProfileCard(person: person, session: session)
        else if (me.isLoading)
          const HueLoading(height: 120)
        else if (me.hasError)
          HueError(error: me.error!, onRetry: () => ref.invalidate(meProvider))
        else
          const SignInAgain(next: '/me'),
        ?step,
        const _YourThings(),
        if (person != null) HowYouTravel(person: person),
        HueGroup(
          title: 'Help',
          children: [
            HueRow(
              icon: Icons.support_agent_outlined,
              title: 'Ask for help',
              sub: 'Niya, our AI, or a creator',
              onTap: () => context.push('/help'),
            ),
            HueRow(
              icon: Icons.explore_outlined,
              title: 'How Travelhues works',
              onTap: () => context.push('/how'),
            ),
          ],
        ),
        const ReferCard(),
        if (session.role == SessionRole.traveler) const _BecomeCreator(),
      ],
    );
  }
}

/// The one thing that would help this person's trips most. Gone once done.
Widget? _nextStep(BuildContext context, WidgetRef ref, Person person) {
  final people = ref.watch(travelersProvider).asData?.value;
  if (people == null) return null;
  final mine = people.where((t) => t.isMe).firstOrNull;
  final passport = mine == null ? null : passportNote(mine.passportExpiry);
  final ({IconData icon, String title, String sub, VoidCallback go})? step;
  if (passport == null || passport.warn) {
    final dated = mine != null && mine.passportExpiry.isNotEmpty;
    step = (
      icon: Icons.badge_outlined,
      title: dated ? 'Check your passport' : 'Add your passport expiry date',
      sub: dated ? '${passport!.text}.' : 'Every trip then checks it is valid long enough. We never ask for the number.',
      go: () => showTraveler(context, ref, traveler: mine, isMe: true),
    );
  } else if (person.homeAirport.isEmpty) {
    step = (
      icon: Icons.flight_takeoff_rounded,
      title: 'Where do you fly from?',
      sub: 'New trips then start from your airport.',
      go: () => showHomeLocationSheet(context, current: ''),
    );
  } else {
    step = null;
  }
  if (step == null) return null;
  return HueNote(
    key: const ValueKey('next step'),
    icon: step.icon,
    title: step.title,
    sub: step.sub,
    onTap: step.go,
  );
}

class _YourThings extends ConsumerWidget {
  const _YourThings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bought = ref.watch(boughtTripsProvider).asData?.value.length ?? 0;
    final open = (ref.watch(myOrdersProvider).asData?.value ?? const <Json>[])
        .where((o) => o.s('kind') != 'content' && isOpenOrder(o))
        .length;
    return HueGroup(
      title: 'Your things',
      children: [
        HueRow(
          icon: Icons.forum_outlined,
          title: 'Calls and DMs',
          sub: 'With creators you booked',
          value: open > 0 ? '$open open' : '',
          onTap: () => context.push('/orders'),
        ),
        HueRow(
          icon: Icons.map_outlined,
          title: 'Trips from creators',
          sub: 'Ones you bought or had made for you',
          value: bought > 0 ? '$bought' : '',
          onTap: () => context.push('/account/bought'),
        ),
        HueRow(
          icon: Icons.favorite_border_rounded,
          title: 'Saved',
          sub: 'Stays, food, places and reels for later',
          onTap: () => context.push('/account/saved'),
        ),
      ],
    );
  }
}

class _BecomeCreator extends StatelessWidget {
  const _BecomeCreator();

  @override
  Widget build(BuildContext context) => HueCard(
    color: Hue.panel,
    onTap: () => context.push('/join'),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Become a creator',
                style: Hue.body(
                  16,
                  weight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Sell your trips, take calls and earn from bookings.',
                style: Hue.body(13, color: Colors.white70, height: 1.4),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        const Icon(Icons.arrow_forward_rounded, color: Hue.peach),
      ],
    ),
  );
}

class _Guest extends StatelessWidget {
  const _Guest();

  @override
  Widget build(BuildContext context) => HuePage(
    title: 'Me',
    children: [
      HueCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Keep everything in one place', style: Hue.display(20)),
            const SizedBox(height: 4),
            Text(
              'Sign in and your plans, bookings and tickets follow you to any phone.',
              style: Hue.body(14, color: Hue.muted, height: 1.4),
            ),
            const SizedBox(height: 14),
            HueButton(
              'Sign in',
              onPressed: () => context.push(signInFor('/me')),
            ),
            const SizedBox(height: 8),
            HueButton(
              'Create an account',
              secondary: true,
              onPressed: () => context.push('/signup'),
            ),
          ],
        ),
      ),
      const LooksCard(),
      HueGroup(
        children: [
          HueRow(
            icon: Icons.explore_outlined,
            title: 'How Travelhues works',
            onTap: () => context.push('/how'),
          ),
          HueRow(
            icon: Icons.support_agent_outlined,
            title: 'Help',
            onTap: () => context.push('/help'),
          ),
          HueRow(
            icon: Icons.description_outlined,
            title: 'Terms',
            onTap: () => openLegal('terms'),
          ),
          HueRow(
            icon: Icons.privacy_tip_outlined,
            title: 'Privacy',
            onTap: () => openLegal('privacy'),
          ),
        ],
      ),
    ],
  );
}

/// Me > Trips from creators (`/account/bought`).
class BoughtTripsScreen extends ConsumerWidget {
  const BoughtTripsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trips = ref.watch(boughtTripsProvider);
    return HuePage(
      back: true,
      onBack: () => context.canPop() ? context.pop() : context.go('/me'),
      title: 'Trips from creators',
      sub: 'Open one to plan your own dates with it',
      onRefresh: () async => ref.invalidate(boughtTripsProvider),
      children: trips.when(
        skipLoadingOnReload: true,
        loading: () => const [HueLoading(height: 240)],
        error: (e, _) => [
          HueError(
            error: e,
            onRetry: () => ref.invalidate(boughtTripsProvider),
          ),
        ],
        data: (list) => list.isEmpty
            ? [
                HueCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('None yet', style: Hue.display(20)),
                      const SizedBox(height: 4),
                      Text(
                        'Buy a creator\'s trip, or ask one to plan yours, and it stays here.',
                        style: Hue.body(14, color: Hue.muted, height: 1.4),
                      ),
                      const SizedBox(height: 14),
                      HueButton(
                        'See creators\' trips',
                        onPressed: () =>
                            context.go('/discover?source=Creators'),
                      ),
                    ],
                  ),
                ),
              ]
            : [
                for (final TripCard trip in list)
                  TripListCard(
                    key: ValueKey(trip.id),
                    trip: trip,
                    onTap: () => context.push('/t/${trip.id}'),
                  ),
              ],
      ),
    );
  }
}
