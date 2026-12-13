import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/account/account_screen.dart';
import '../features/account/account_settings_screen.dart';
import '../features/account/edit_profile_screen.dart';
import '../features/admin/admin_screen.dart';
import '../features/auth/login_screens.dart';
import '../features/creator/creator_account_screen.dart';
import '../features/creator/creator_screens.dart';
import '../features/creators/creator_profile_screen.dart';
import '../features/creators/creators_screen.dart';
import '../features/deals/deals_screens.dart';
import '../features/destinations/destinations_screen.dart';
import '../features/prototype/trip_detail_screen.dart';
import '../features/intro/intro_screen.dart';
import '../features/intro/intro_store.dart';
import '../features/onboarding/invite_screen.dart';
import '../features/onboarding/quiz/draft_screen.dart';
import '../features/onboarding/quiz/onboarding_models.dart';
import '../features/onboarding/quiz/onboarding_routing.dart';
import '../features/onboarding/quiz/onboarding_store.dart';
import '../features/onboarding/quiz/quiz_screen.dart';
import '../features/onboarding/waitlist_screen.dart';
import '../features/plans/itinerary_planner_screen.dart';
import '../features/plans/plans_home_screen.dart';
import '../features/prototype/hues_screen.dart';
import '../features/prototype/profile_screen.dart';
import '../features/prototype/saved_screen.dart';
import '../features/prototype/trips_screen.dart';
import '../features/prototype/explore_screen.dart';
import '../features/search/search_screen.dart';
import '../features/stories/story_detail_screen.dart';
import '../shared/widgets/pill_nav.dart';
import '../features/studio/blog_form_screen.dart';
import '../features/trips/expense_form_screen.dart';
import '../features/trips/expenses_screen.dart';
import '../features/trips/reservation_form_screen.dart';
import '../features/trips/reservations_screen.dart';
import '../features/trips/travellers_screen.dart';
import '../features/trips/trip_setup_screen.dart';
import '../features/trips/trip_invite_screen.dart';
import '../features/trips/inbox_screen.dart';
import '../features/trips/vault_screen.dart';
import '../features/trips/chat_screen.dart';
import '../features/trips/share_target_screen.dart';
import '../features/studio/plan_form_screen.dart';
import '../features/studio/short_form_screen.dart';
import '../features/studio/spot_form_screen.dart';
import '../features/studio/story_desk_screen.dart';
import '../features/studio/story_form_screen.dart';
import '../shared/widgets/motion.dart';
import 'env.dart';
import 'fresh_account.dart';
import 'session.dart';
import 'session_controller.dart';

final _rootKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final start = AppEnv.initialRoute.trim();
  // Keep one router. Reading the session here, instead of watching it,
  // stops a new account from being thrown back to the sign-in screen
  // when the session is saved.
  final refresh = _SessionRefresh(ref);

  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: start.isEmpty ? '/' : start,
    refreshListenable: refresh,
    redirect: (context, state) {
      final sessionAsync = ref.read(sessionProvider);
      final session = sessionAsync.asData?.value;
      final path = state.uri.path;
      if (path == '/welcome') return '/onboarding';
      if (path == '/account/saved') return '/saved';
      final loggingIn = path.startsWith('/login') || path == '/signup';
      final needsSession = path.startsWith('/storefront') ||
          path.startsWith('/studio') ||
          path.startsWith('/admin') ||
          path == '/creator-account' ||
          path.startsWith('/account/');

      if (sessionAsync.isLoading) return null;
      if (AppEnv.mockMode && path == '/intro') return '/';
      if (!AppEnv.mockMode && shouldShowIntro(
        seen: ref.read(introSeenProvider).asData?.value,
        signedIn: session != null,
        path: path,
      )) {
        return '/intro';
      }
      if (session == null && needsSession) {
        final login = path.startsWith('/storefront') || path.startsWith('/studio')
            ? '/login/tcc'
            : path.startsWith('/admin')
                ? '/login/admin'
                : '/login/user';
        return '$login?next=${Uri.encodeComponent(state.uri.path)}';
      }
      if (session != null && loggingIn) {
        final record = ref.read(onboardingControllerProvider).asData?.value;
        final back = safeReturnPath(state.uri.queryParameters['next']);
        final destination = postAuthDestination(
          role: session.role,
          signupRoute: path == '/signup',
          purpose: record?.purpose ?? AuthPurpose.signIn,
          status: record?.status,
          freshAccount: ref.read(freshAccountProvider),
          reachedDraft: record?.answers.reachedDraft ?? false,
          returnPath: back,
        );
        return introRouteAfterLogin(
              seen: ref.read(introSeenProvider).asData?.value,
              role: session.role,
              destination: destination,
            ) ??
            destination;
      }
      if (session != null && path.startsWith('/admin') && session.role != SessionRole.admin) {
        return homeForRole(session.role);
      }
      if (session != null &&
          (path.startsWith('/storefront') || path.startsWith('/studio')) &&
          session.role == SessionRole.traveler) {
        return '/';
      }
      if (session?.role == SessionRole.tcc && path == '/') {
        return '/storefront';
      }
      if (session?.role == SessionRole.admin && path == '/') {
        return '/admin';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/intro',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => IntroScreen(
          next: safeReturnPath(state.uri.queryParameters['next']),
        ),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) => const LoginChooserScreen(),
        routes: [
          GoRoute(
            path: 'user',
            builder: (_, state) => AuthFormScreen(
              mode: 'login',
              intent: 'traveler',
              next: state.uri.queryParameters['next'],
            ),
          ),
          GoRoute(
            path: 'tcc',
            builder: (_, state) => AuthFormScreen(
              mode: 'login',
              intent: 'tcc',
              next: state.uri.queryParameters['next'],
            ),
          ),
          GoRoute(
            path: 'admin',
            builder: (_, state) => AuthFormScreen(
              mode: 'login',
              intent: 'admin',
              next: state.uri.queryParameters['next'],
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/signup',
        builder: (_, state) => AuthFormScreen(
          mode: 'signup',
          intent: 'traveler',
          next: state.uri.queryParameters['next'],
        ),
      ),
      GoRoute(
        path: '/onboarding',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => QuizScreen(tweak: state.uri.queryParameters['tweak'] == '1'),
        routes: [
          GoRoute(
            path: 'plan',
            parentNavigatorKey: _rootKey,
            builder: (_, _) => const DraftPlanScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/join',
        builder: (_, _) => const WaitlistScreen(),
        routes: [
          GoRoute(
            path: 'received',
            builder: (_, state) => RequestReceivedScreen(
              name: state.uri.queryParameters['name'] ?? '',
            ),
          ),
          GoRoute(
            path: ':token',
            builder: (_, state) => InviteScreen(token: state.pathParameters['token']!),
          ),
        ],
      ),
      GoRoute(
        path: '/studio/new',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const StoryFormScreen(),
      ),
      GoRoute(
        path: '/studio/short',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => ShortFormScreen(
          initialStorySlug: state.uri.queryParameters['story'],
        ),
      ),
      GoRoute(
        path: '/studio/:slug',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => StoryDeskScreen(slug: state.pathParameters['slug']!),
        routes: _deskRoutes(trip: false),
      ),
      GoRoute(
        path: '/stories/:creator/:slug',
        parentNavigatorKey: _rootKey,
        builder: (context, state) => StoryDetailScreen(
          creatorUsername: state.pathParameters['creator']!,
          slug: state.pathParameters['slug']!,
        ),
        routes: [
          GoRoute(
            path: 'itineraries/:itinerarySlug',
            parentNavigatorKey: _rootKey,
            builder: (context, state) => ItineraryPlannerScreen(
              storySlug: state.pathParameters['slug']!,
              itinerarySlug: state.pathParameters['itinerarySlug']!,
              adopt: true,
            ),
          ),
          GoRoute(
            path: 'blogs/:blogSlug',
            parentNavigatorKey: _rootKey,
            builder: (context, state) => BlogScreen(
              storySlug: state.pathParameters['slug']!,
              blogSlug: state.pathParameters['blogSlug']!,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/my-plans',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const PlansHomeScreen(),
      ),
      GoRoute(
        path: '/trip-demo',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const PrototypeTripDetailScreen(),
      ),
      GoRoute(
        path: '/plans/new',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => TripSetupScreen(
          sourceStory: state.uri.queryParameters['story'],
          sourceItinerary: state.uri.queryParameters['itinerary'],
          resumeSlug: state.uri.queryParameters['resume'],
        ),
      ),
      GoRoute(
        path: '/plans/share',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => ShareTargetScreen(text: state.uri.queryParameters['text'] ?? ''),
      ),
      GoRoute(
        path: '/trip-invite/:token',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => TripInviteScreen(token: state.pathParameters['token']!),
      ),
      GoRoute(
        path: '/plans/:slug',
        parentNavigatorKey: _rootKey,
        builder: (context, state) => StoryDeskScreen(
          slug: state.pathParameters['slug']!,
          trip: true,
        ),
        routes: [
          ..._deskRoutes(trip: true),
          // Planning together: travellers, reservations and shared expenses.
          GoRoute(
            path: 'travellers',
            parentNavigatorKey: _rootKey,
            builder: (_, state) => TravellersScreen(slug: state.pathParameters['slug']!),
          ),
          GoRoute(
            path: 'inbox',
            parentNavigatorKey: _rootKey,
            builder: (_, state) => InboxScreen(slug: state.pathParameters['slug']!),
          ),
          GoRoute(
            path: 'vault',
            parentNavigatorKey: _rootKey,
            builder: (_, state) => VaultScreen(slug: state.pathParameters['slug']!),
          ),
          GoRoute(
            path: 'chat',
            parentNavigatorKey: _rootKey,
            builder: (_, state) => ChatScreen(slug: state.pathParameters['slug']!),
          ),
          GoRoute(
            path: 'reservations',
            parentNavigatorKey: _rootKey,
            builder: (_, state) => ReservationsScreen(slug: state.pathParameters['slug']!),
            routes: [
              GoRoute(
                path: 'new',
                parentNavigatorKey: _rootKey,
                builder: (_, state) => ReservationFormScreen(slug: state.pathParameters['slug']!),
              ),
              GoRoute(
                path: ':id',
                parentNavigatorKey: _rootKey,
                builder: (_, state) => ReservationFormScreen(
                  slug: state.pathParameters['slug']!,
                  reservationId: state.pathParameters['id'],
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'expenses',
            parentNavigatorKey: _rootKey,
            builder: (_, state) => ExpensesScreen(slug: state.pathParameters['slug']!),
            routes: [
              GoRoute(
                path: 'new',
                parentNavigatorKey: _rootKey,
                builder: (_, state) => ExpenseFormScreen(
                  slug: state.pathParameters['slug']!,
                  initialTitle: state.uri.queryParameters['title'],
                  initialAmount: state.uri.queryParameters['amount'],
                ),
              ),
              GoRoute(
                path: ':id',
                parentNavigatorKey: _rootKey,
                builder: (_, state) => ExpenseFormScreen(
                  slug: state.pathParameters['slug']!,
                  expenseId: state.pathParameters['id'],
                ),
              ),
            ],
          ),
          GoRoute(
            path: 'itineraries/:itinerarySlug',
            parentNavigatorKey: _rootKey,
            builder: (context, state) => ItineraryPlannerScreen(
              storySlug: state.pathParameters['slug']!,
              itinerarySlug: state.pathParameters['itinerarySlug']!,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/u/:username',
        parentNavigatorKey: _rootKey,
        builder: (context, state) =>
            CreatorProfileScreen(username: state.pathParameters['username']!),
      ),
      GoRoute(
        path: '/deals',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const DealsScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (context, state) => DealDetailScreen(
              id: state.pathParameters['id']!,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/destinations',
        parentNavigatorKey: _rootKey,
        builder: (context, state) => DestinationsScreen(
          country: state.uri.queryParameters['country'] ?? '',
        ),
      ),
      GoRoute(
        path: '/creators',
        parentNavigatorKey: _rootKey,
        builder: (context, state) => CreatorsScreen(
          initialCountry: state.uri.queryParameters['country'] ?? '',
          initialQuery: state.uri.queryParameters['q'] ?? '',
        ),
      ),
      GoRoute(
        path: '/search',
        parentNavigatorKey: _rootKey,
        builder: (context, state) => SearchScreen(
          initialQuery: state.uri.queryParameters['q'] ?? '',
        ),
      ),
      GoRoute(
        path: '/account/home',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const AccountScreen(),
      ),
      GoRoute(
        path: '/account/edit',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const EditProfileScreen(),
      ),
      GoRoute(
        path: '/account/settings',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const AccountSettingsScreen(),
      ),
      GoRoute(
        path: '/admin',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const AdminScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return RoleNavShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const PrototypeExploreScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/saved', builder: (_, _) => const PrototypeSavedScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/plans', builder: (_, _) => const PrototypeTripsScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/hues', builder: (_, _) => const PrototypeHuesScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/account', builder: (_, _) => const PrototypeProfileScreen()),
            ],
          ),
        ],
      ),
      // Creator shell (parallel branch set)
      StatefulShellRoute(
        navigatorContainerBuilder: _fadeBranches,
        builder: (context, state, navigationShell) {
          return RoleNavShell(navigationShell: navigationShell, creator: true);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/storefront',
                builder: (_, _) => const StorefrontHomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/studio',
                builder: (_, _) => const StudioScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/storefront/new',
                builder: (_, _) => const CreateHubScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/storefront/profile',
                builder: (_, _) => const _OwnStorefront(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/creator-account',
                builder: (_, _) => const CreatorAccountScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

/// The creator's own public page, shown as a tab.
class _OwnStorefront extends ConsumerWidget {
  const _OwnStorefront();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final username = ref.watch(sessionProvider).value?.username ?? '';
    if (username.isEmpty) return const Scaffold(body: ThLoading(rows: 3));
    return CreatorProfileScreen(username: username, embedded: true);
  }
}

/// Cross-fades between tab branches while keeping each branch alive.
///
/// The fade has to keep ticking after a tab is left. Disabling tickers on
/// the opacity itself freezes the old page at full strength, so the bar
/// moves and the screen does not.
Widget _fadeBranches(BuildContext context, StatefulNavigationShell shell, List<Widget> children) {
  return Stack(
    fit: StackFit.expand,
    children: [
      for (var i = 0; i < children.length; i++)
        _BranchLayer(
          visible: i == shell.currentIndex,
          child: children[i],
        ),
    ],
  );
}

class _BranchLayer extends StatelessWidget {
  const _BranchLayer({required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: ThMotion.medium,
        curve: ThMotion.out,
        child: AnimatedSlide(
          offset: visible ? Offset.zero : const Offset(0, 0.012),
          duration: ThMotion.medium,
          curve: ThMotion.out,
          child: TickerMode(
            enabled: visible,
            child: child,
          ),
        ),
      ),
    );
  }
}

class RoleNavShell extends ConsumerWidget {
  const RoleNavShell({
    super.key,
    required this.navigationShell,
    this.creator = false,
  });

  final StatefulNavigationShell navigationShell;
  final bool creator;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(sessionProvider).value?.role ?? SessionRole.traveler;
    final isTcc = creator || role == SessionRole.tcc;

    const creatorItems = [
      (label: 'Home', icon: Icons.grid_view_outlined, selected: Icons.grid_view_rounded),
      (label: 'Stories', icon: Icons.edit_note_outlined, selected: Icons.edit_note_rounded),
      (label: 'Create', icon: Icons.add_circle_outline, selected: Icons.add_circle_rounded),
      (label: 'Storefront', icon: Icons.storefront_outlined, selected: Icons.storefront_rounded),
      (label: 'Profile', icon: Icons.person_outline_rounded, selected: Icons.person_rounded),
    ];
    const travelerItems = [
      (label: 'Explore', icon: Icons.explore_outlined, selected: Icons.explore_rounded),
      (label: 'Saved', icon: Icons.bookmark_border_rounded, selected: Icons.bookmark_rounded),
      (label: 'Trips', icon: Icons.luggage_outlined, selected: Icons.luggage_rounded),
      (label: 'Hues', icon: Icons.play_circle_outline_rounded, selected: Icons.play_circle_rounded),
      (label: 'Profile', icon: Icons.person_outline_rounded, selected: Icons.person_rounded),
    ];
    final items = isTcc ? creatorItems : travelerItems;

    final paths = isTcc
        ? const [
            '/storefront',
            '/studio',
            '/storefront/new',
            '/storefront/profile',
            '/creator-account',
          ]
        : const ['/', '/saved', '/plans', '/hues', '/account'];

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: PillNav(
        index: navigationShell.currentIndex.clamp(0, items.length - 1),
        items: [
          for (final item in items)
            PillNavItem(label: item.label, icon: item.icon, selected: item.selected),
        ],
        onSelected: (index) {
          if (creator == isTcc) {
            navigationShell.goBranch(
              index,
              initialLocation: index == navigationShell.currentIndex,
            );
          } else {
            context.go(paths[index]);
          }
        },
      ),
    );
  }
}

class _SessionRefresh extends ChangeNotifier {
  _SessionRefresh(this._ref) {
    _ref.listen(sessionProvider, (_, _) => notifyListeners());
    _ref.listen(introSeenProvider, (_, _) => notifyListeners());
    _ref.listen(onboardingControllerProvider, (_, _) => notifyListeners());
    _ref.listen(freshAccountProvider, (_, _) => notifyListeners());
  }

  final Ref _ref;
}

/// Add / edit screens under a story desk, shared by creator stories
/// (`/studio/:slug`) and traveler trips (`/plans/:slug`).
List<RouteBase> _deskRoutes({required bool trip}) => [
      GoRoute(
        path: 'edit',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => StoryFormScreen(slug: state.pathParameters['slug'], trip: trip),
      ),
      GoRoute(
        path: 'spots/new',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => SpotFormScreen(storySlug: state.pathParameters['slug']!, trip: trip),
      ),
      GoRoute(
        path: 'spots/:id',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => SpotFormScreen(
          storySlug: state.pathParameters['slug']!,
          spotId: state.pathParameters['id'],
          trip: trip,
        ),
      ),
      GoRoute(
        path: 'plans/new',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => PlanFormScreen(storySlug: state.pathParameters['slug']!, trip: trip),
      ),
      GoRoute(
        path: 'plans/:id',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => PlanFormScreen(
          storySlug: state.pathParameters['slug']!,
          planSlug: state.pathParameters['id'],
          trip: trip,
        ),
      ),
      if (!trip) ...[
        GoRoute(
          path: 'blogs/new',
          parentNavigatorKey: _rootKey,
          builder: (_, state) => BlogFormScreen(storySlug: state.pathParameters['slug']!),
        ),
        GoRoute(
          path: 'blogs/:id',
          parentNavigatorKey: _rootKey,
          builder: (_, state) => BlogFormScreen(
            storySlug: state.pathParameters['slug']!,
            blogSlug: state.pathParameters['id'],
          ),
        ),
      ],
    ];
