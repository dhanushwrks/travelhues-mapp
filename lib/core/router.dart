import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/account/account_screen.dart';
import '../features/account/edit_profile_screen.dart';
import '../features/account/saved_screen.dart';
import '../features/admin/admin_screen.dart';
import '../features/auth/login_screens.dart';
import '../features/creator/creator_screens.dart';
import '../features/creators/creator_profile_screen.dart';
import '../features/creators/creators_screen.dart';
import '../features/deals/deals_screens.dart';
import '../features/destinations/destinations_screen.dart';
import '../features/explore/explore_screen.dart';
import '../features/hues/hues_screen.dart';
import '../features/onboarding/invite_screen.dart';
import '../features/onboarding/traveler_welcome_screen.dart';
import '../features/onboarding/waitlist_screen.dart';
import '../features/plans/itinerary_planner_screen.dart';
import '../features/plans/plans_home_screen.dart';
import '../features/search/search_screen.dart';
import '../features/stories/story_detail_screen.dart';
import '../shared/widgets/pill_nav.dart';
import '../features/studio/blog_form_screen.dart';
import '../features/studio/plan_form_screen.dart';
import '../features/studio/short_form_screen.dart';
import '../features/studio/spot_form_screen.dart';
import '../features/studio/story_desk_screen.dart';
import '../features/studio/story_form_screen.dart';
import '../shared/widgets/motion.dart';
import 'env.dart';
import 'session.dart';
import 'session_controller.dart';

final _rootKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final sessionAsync = ref.watch(sessionProvider);
  final start = AppEnv.initialRoute.trim();

  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: start.isEmpty ? '/' : start,
    refreshListenable: _SessionRefresh(ref),
    redirect: (context, state) {
      final session = sessionAsync.asData?.value;
      final path = state.uri.path;
      final loggingIn = path.startsWith('/login') || path == '/signup';
      final needsSession = path.startsWith('/storefront') ||
          path.startsWith('/studio') ||
          path.startsWith('/admin') ||
          path == '/welcome' ||
          path == '/creator-account' ||
          path.startsWith('/account/');

      if (sessionAsync.isLoading) return null;
      if (session == null && needsSession) {
        return path.startsWith('/storefront') || path.startsWith('/studio')
            ? '/login/tcc'
            : path.startsWith('/admin')
                ? '/login/admin'
                : '/login/user';
      }
      if (session != null && loggingIn) {
        return homeForRole(session.role);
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
        path: '/login',
        builder: (_, _) => const LoginChooserScreen(),
        routes: [
          GoRoute(
            path: 'user',
            builder: (_, _) =>
                const AuthFormScreen(mode: 'login', intent: 'traveler'),
          ),
          GoRoute(
            path: 'tcc',
            builder: (_, _) => const AuthFormScreen(mode: 'login', intent: 'tcc'),
          ),
          GoRoute(
            path: 'admin',
            builder: (_, _) =>
                const AuthFormScreen(mode: 'login', intent: 'admin'),
          ),
        ],
      ),
      GoRoute(
        path: '/signup',
        builder: (_, _) =>
            const AuthFormScreen(mode: 'signup', intent: 'traveler'),
      ),
      GoRoute(
        path: '/welcome',
        builder: (_, _) => const TravelerWelcomeScreen(),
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
        builder: (_, _) => const ShortFormScreen(),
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
        path: '/plans/new',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const StoryFormScreen(trip: true),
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
        builder: (_, _) => const CreatorsScreen(),
      ),
      GoRoute(
        path: '/account/saved',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const SavedScreen(),
      ),
      GoRoute(
        path: '/account/edit',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const EditProfileScreen(),
      ),
      GoRoute(
        path: '/admin',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const AdminScreen(),
      ),
      StatefulShellRoute(
        navigatorContainerBuilder: _fadeBranches,
        builder: (context, state, navigationShell) {
          return RoleNavShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const ExploreScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/search',
                builder: (context, state) => SearchScreen(
                  initialQuery: state.uri.queryParameters['q'] ?? '',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/hues', builder: (_, _) => const HuesScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/plans',
                builder: (_, _) => const PlansHomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/account', builder: (_, _) => const AccountScreen()),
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
                builder: (_, _) => const AccountScreen(),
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
Widget _fadeBranches(BuildContext context, StatefulNavigationShell shell, List<Widget> children) {
  return Stack(
    fit: StackFit.expand,
    children: [
      for (var i = 0; i < children.length; i++)
        IgnorePointer(
          ignoring: i != shell.currentIndex,
          child: TickerMode(
            enabled: i == shell.currentIndex,
            child: AnimatedOpacity(
              opacity: i == shell.currentIndex ? 1 : 0,
              duration: ThMotion.medium,
              curve: ThMotion.out,
              child: AnimatedSlide(
                offset: i == shell.currentIndex ? Offset.zero : const Offset(0, 0.012),
                duration: ThMotion.medium,
                curve: ThMotion.out,
                child: children[i],
              ),
            ),
          ),
        ),
    ],
  );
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
      (label: 'Search', icon: Icons.search_rounded, selected: Icons.manage_search_rounded),
      (label: 'Hues', icon: Icons.play_circle_outline_rounded, selected: Icons.play_circle_rounded),
      (label: 'My plans', icon: Icons.luggage_outlined, selected: Icons.luggage_rounded),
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
        : const ['/', '/search', '/hues', '/plans', '/account'];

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
