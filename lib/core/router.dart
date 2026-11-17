import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/account/account_screen.dart';
import '../features/auth/login_screens.dart';
import '../features/creators/creators_screen.dart';
import '../features/deals/deals_screens.dart';
import '../features/destinations/destinations_screen.dart';
import '../features/explore/explore_screen.dart';
import '../features/hues/hues_screen.dart';
import '../features/search/search_screen.dart';
import '../features/stories/story_detail_screen.dart';
import '../shared/widgets/app_shell.dart';
import 'session.dart';
import 'session_controller.dart';

final _rootKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final sessionAsync = ref.watch(sessionProvider);

  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: '/',
    refreshListenable: _SessionRefresh(ref),
    redirect: (context, state) {
      final session = sessionAsync.asData?.value;
      final path = state.uri.path;
      final loggingIn = path.startsWith('/login') || path == '/signup';

      if (session != null && loggingIn) {
        return homeForRole(session.role);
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
        path: '/stories/:creator/:slug',
        parentNavigatorKey: _rootKey,
        builder: (context, state) => StoryDetailScreen(
          creatorUsername: state.pathParameters['creator']!,
          slug: state.pathParameters['slug']!,
        ),
      ),
      GoRoute(
        path: '/u/:username',
        parentNavigatorKey: _rootKey,
        builder: (context, state) => PlaceholderScreen(
          title: '@${state.pathParameters['username']}',
          subtitle: 'Creator profile parity comes next.',
        ),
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
        builder: (_, _) => const PlaceholderScreen(title: 'Saved'),
      ),
      GoRoute(
        path: '/account/edit',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const PlaceholderScreen(title: 'Edit profile'),
      ),
      GoRoute(
        path: '/admin',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const PlaceholderScreen(
          title: 'Admin',
          subtitle: 'Admin desk screens are stubbed for parity backlog.',
        ),
      ),
      StatefulShellRoute.indexedStack(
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
                builder: (_, _) => const PlaceholderScreen(title: 'My plans'),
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
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return RoleNavShell(navigationShell: navigationShell, creator: true);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/storefront',
                builder: (_, _) => const PlaceholderScreen(
                  title: 'Storefront',
                  subtitle: 'Creator home — parity backlog.',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/studio',
                builder: (_, _) => const PlaceholderScreen(
                  title: 'Stories',
                  subtitle: 'Creator studio — parity backlog.',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/storefront/new',
                builder: (_, _) => const PlaceholderScreen(
                  title: 'Create',
                  subtitle: 'Creator publish hub — parity backlog.',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/storefront/profile',
                builder: (_, _) => const PlaceholderScreen(
                  title: 'My storefront',
                  subtitle: 'Public creator page — parity backlog.',
                ),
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

    final items = isTcc
        ? const [
            (label: 'Home', icon: Icons.grid_view_rounded, path: '/storefront'),
            (label: 'Stories', icon: Icons.edit_note_rounded, path: '/studio'),
            (label: 'Create', icon: Icons.add_circle_outline, path: '/storefront/new'),
            (label: 'Storefront', icon: Icons.storefront_outlined, path: '/storefront/profile'),
            (label: 'Profile', icon: Icons.person_outline, path: '/account'),
          ]
        : const [
            (label: 'Explore', icon: Icons.explore_outlined, path: '/'),
            (label: 'Search', icon: Icons.search, path: '/search'),
            (label: 'Hues', icon: Icons.play_circle_outline, path: '/hues'),
            (label: 'My plans', icon: Icons.luggage_outlined, path: '/plans'),
            (label: 'Profile', icon: Icons.person_outline, path: '/account'),
          ];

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
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex.clamp(0, items.length - 1),
        onDestinationSelected: (index) {
          final path = paths[index];
          if (creator == isTcc) {
            navigationShell.goBranch(
              index,
              initialLocation: index == navigationShell.currentIndex,
            );
          } else {
            context.go(path);
          }
        },
        destinations: [
          for (final item in items)
            NavigationDestination(icon: Icon(item.icon), label: item.label),
        ],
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
