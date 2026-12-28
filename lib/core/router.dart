import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/account/account_screen.dart';
import '../features/account/account_settings_screen.dart';
import '../features/account/edit_profile_screen.dart';
import '../features/account/how_it_works_screen.dart';
import '../features/account/me_screen.dart';
import '../features/account/saved_screen.dart';
import '../features/reels/reel_screen.dart';
import '../features/admin/admin_screen.dart';
import '../features/auth/login_screens.dart';
import '../features/auth/new_password_screen.dart';
import '../features/creator/creator_account_screen.dart';
import '../features/creator/creator_screens.dart';
import '../features/creators/creator_profile_screen.dart';
import '../features/creators/creators_screen.dart';
import '../features/deals/deals_screens.dart';
import '../features/destinations/destinations_screen.dart';
import '../features/discover/discover_screen.dart';
import '../features/hues/hues_screen.dart';
import '../features/intro/intro_screen.dart';
import '../features/intro/intro_store.dart';
import '../features/onboarding/invite_screen.dart';
import '../features/onboarding/traveler_welcome_screen.dart';
import '../features/onboarding/waitlist_screen.dart';
import '../features/creator_studio/promo_group_screen.dart';
import '../features/creator_studio/publish_trip_screen.dart';
import '../features/creator_studio/trip_notes.dart' show NoteFormScreen;
import '../features/creator_studio/studio_earn.dart';
import '../features/creator_studio/studio_home.dart';
import '../features/creator_studio/studio_inbox.dart';
import '../features/creator_studio/studio_shop.dart';
import '../features/creator_studio/studio_trips.dart';
import '../features/creator_studio/studio_videos.dart';
import '../features/planner/pro.dart';
import '../features/planner/watch_screen.dart';
import '../features/planner/ai_plan_screen.dart';
import '../features/india/india_screen.dart';
import '../features/places/place_for_trip.dart';
import '../features/places/place_page_models.dart' show GuideKind;
import '../features/places/place_page_screen.dart';
import '../features/planner/new_trip_screen.dart';
import '../features/planner/share_trip_sheet.dart';
import '../features/trips/shared_booking.dart';
import '../features/planner/itinerary_view.dart';
import '../features/planner/packing.dart';
import '../features/planner/close_day_screen.dart';
import '../features/planner/help_screen.dart';
import '../features/planner/journal_writer_screen.dart';
import '../features/planner/journal_screen.dart';
import '../features/planner/recap_screen.dart';
import '../features/planner/plan_screen.dart';
import '../features/planner/today_screen.dart';
import '../features/planner/template_screen.dart';
import '../features/planner/creator_extras.dart' show TripNoteScreen;
import '../features/planner/found_booking_screen.dart';
import '../features/planner/found_bookings.dart';
import '../features/planner/home_screen.dart';
import '../features/planner/traveler_tabs.dart';
import '../features/planner/travelers.dart';
import '../features/plans/itinerary_planner_screen.dart';
import '../features/plans/plans_home_screen.dart';
import '../features/stories/story_detail_screen.dart';
import '../features/planner/start_sheet.dart';
import '../shared/widgets/nav_icons.dart';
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
import '../features/creator_studio/services_screen.dart';
import '../features/creator_studio/setup_screen.dart';
import '../features/notifications/notifications.dart';
import '../features/notifications/notifications_screen.dart';
import '../features/orders/order_labels.dart' show needsMe;
import '../features/orders/order_live.dart';
import '../features/orders/order_screen.dart';
import '../features/orders/ask_creator_screen.dart';
import '../features/orders/orders_repository.dart';
import '../features/orders/orders_screen.dart';
import '../shared/widgets/motion.dart';
import '../shared/hue/hue_kit.dart';
import 'env.dart';
import 'session.dart';
import 'session_controller.dart';

final _rootKey = GlobalKey<NavigatorState>();

/// All there is without an account: the first tour, signing in or up, and
/// asking to join as a creator. Everything else needs a traveller or creator.
bool openToAll(String path) =>
    path == '/intro' ||
    path == '/login' ||
    path.startsWith('/login/') ||
    path == '/signup' ||
    path == '/new-password' ||
    path == '/join' ||
    path.startsWith('/join/');

/// Where someone who is not signed in goes instead of [uri], which opens as
/// soon as they are in.
String signInPage(Uri uri) {
  final path = uri.path;
  if (path == '/' || path.isEmpty) return '/login';
  final next = '?next=${Uri.encodeComponent(uri.toString())}';
  return path.startsWith('/admin') ? '/login/admin$next' : '/login$next';
}

bool _isCreatorPath(String path) =>
    path.startsWith('/storefront') ||
    path.startsWith('/studio') ||
    path.startsWith('/creator/') ||
    path == '/creator-account';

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
    errorBuilder: (context, _) => HuePage(
      title: 'This page is not here',
      sub: 'The link may be old, or it was typed wrong.',
      children: [
        const SizedBox(height: 16),
        HueButton('Go to Home', onPressed: () => context.go('/')),
      ],
    ),
    redirect: (context, state) {
      final sessionAsync = ref.read(sessionProvider);
      final session = sessionAsync.asData?.value;
      final path = state.uri.path;
      final loggingIn = path.startsWith('/login') || path == '/signup';

      if (sessionAsync.isLoading) return null;
      if (shouldShowIntro(
        seen: ref.read(introSeenProvider).asData?.value,
        signedIn: session != null,
        path: path,
      )) {
        return '/intro';
      }
      if (session == null) return openToAll(path) ? null : signInPage(state.uri);
      if (loggingIn) {
        final destination = landingAfterLogin(
          session.role,
          safeReturnPath(state.uri.queryParameters['next']),
          creator: session.isCreator,
        );
        return introRouteAfterLogin(
              seen: ref.read(introSeenProvider).asData?.value,
              role: session.role,
              destination: destination,
            ) ??
            destination;
      }
      if (path.startsWith('/admin') && session.role != SessionRole.admin) {
        return homeForRole(session.role);
      }
      if (_isCreatorPath(path) && session.role == SessionRole.traveler) {
        // Their creator side opens when its tabs are on screen, see RoleNavShell.
        if (!session.isCreator) return '/';
      }
      if (session.role == SessionRole.tcc && path == '/') {
        return '/storefront';
      }
      if (session.role == SessionRole.admin && path == '/') {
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
        builder: (_, state) => AuthFormScreen(next: state.uri.queryParameters['next']),
        routes: [
          // Two earlier pages, one for each kind of account.
          for (final old in ['user', 'tcc'])
            GoRoute(path: old, redirect: (_, state) => state.uri.replace(path: '/login').toString()),
          GoRoute(
            path: 'admin',
            builder: (_, state) => AuthFormScreen(
              admin: true,
              next: state.uri.queryParameters['next'],
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/new-password',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => NewPasswordScreen(
          email: state.extra is String ? state.extra! as String : '',
          next: state.uri.queryParameters['next'],
        ),
      ),
      GoRoute(
        path: '/signup',
        builder: (_, state) => AuthFormScreen(
          signup: true,
          next: state.uri.queryParameters['next'],
        ),
      ),
      GoRoute(
        path: '/welcome',
        builder: (_, state) => TravelerWelcomeScreen(
          onlyNew: state.uri.queryParameters['new'] == '1',
          next: safeReturnPath(state.uri.queryParameters['next']),
        ),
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
        path: '/account/saved',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const SavedScreen(),
        routes: [
          GoRoute(
            path: 'in',
            parentNavigatorKey: _rootKey,
            builder: (_, state) => SavedCountryScreen(country: state.uri.queryParameters['country'] ?? ''),
          ),
        ],
      ),
      // A reel shared from another app: keeps it, then shows its places.
      GoRoute(
        path: '/account/reels/add',
        parentNavigatorKey: _rootKey,
        builder: (_, state) {
          final link = state.uri.queryParameters['url'] ?? '';
          return ReelScreen(key: ValueKey(link), link: link);
        },
      ),
      GoRoute(
        path: '/account/reels/:id',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => Seen(topic: 'reel:${state.pathParameters['id']}', child: ReelScreen(id: state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/how',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const HowItWorksScreen(),
      ),
      GoRoute(
        path: '/account',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const AccountScreen(),
      ),
      GoRoute(
        path: '/account/bought',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const BoughtTripsScreen(),
      ),
      GoRoute(
        path: '/how',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const HowItWorksScreen(),
      ),
      GoRoute(
        path: '/account',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const AccountScreen(),
      ),
      GoRoute(
        path: '/account/bought',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const BoughtTripsScreen(),
      ),
      GoRoute(
        path: '/account/travelers',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const TravelersScreen(),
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
      // The guide of one month is part of the page of its place now.
      GoRoute(
        path: '/best/:id',
        redirect: (_, state) {
          final id = state.pathParameters['id']!;
          return '/place/${id.replaceFirst(RegExp(r'-\d{4}-\d{2}$'), '')}?month=${id.split('-').last}';
        },
      ),
      GoRoute(path: '/india', parentNavigatorKey: _rootKey, builder: (_, _) => const IndiaScreen()),
      for (final kind in GuideKind.values)
        GoRoute(
          path: '/${kind.name}/:id',
          parentNavigatorKey: _rootKey,
          builder: (_, state) {
            final query = state.uri.queryParameters;
            final page = PlacePageScreen(
              // One page can open another of the same kind.
              key: ValueKey(state.uri),
              id: state.pathParameters['id']!,
              kind: kind,
              month: (int.tryParse(query['month'] ?? '') ?? 0).clamp(0, 12),
            );
            final trip = query['trip'] ?? '';
            if (trip.isEmpty) return page;
            return ForTrip(
              planId: trip,
              day: int.tryParse(query['day'] ?? '') ?? 0,
              town: query['town'] ?? '',
              child: page,
            );
          },
        ),
      // Trip planner (traveler).
      GoRoute(
        path: '/trips/new',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => NewTripScreen(
          destination: state.uri.queryParametersAll['to']?.firstOrNull ?? '',
          more: state.uri.queryParametersAll['to']?.skip(1).toList() ?? const [],
          wish: state.uri.queryParameters['wish'] ?? '',
          budget: state.uri.queryParameters['budget'] ?? '',
          from: DateTime.tryParse(state.uri.queryParameters['from'] ?? ''),
          until: DateTime.tryParse(state.uri.queryParameters['until'] ?? ''),
          found: state.uri.queryParameters['found'] ?? '',
          past: state.uri.queryParameters['past'] == '1',
        ),
        routes: [
          GoRoute(path: 'browse', parentNavigatorKey: _rootKey, builder: (_, _) => const BrowseTripsScreen()),
          GoRoute(path: 'ai', parentNavigatorKey: _rootKey, builder: (_, _) => const AiPlanScreen()),
        ],
      ),
      GoRoute(
        path: '/trips/plan/:id',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => Seen(
          topic: 'trip:${state.pathParameters['id']}',
          child: PlanScreen(
            id: state.pathParameters['id']!,
            tab: switch (state.uri.queryParameters['tab']) { 'bookings' => 'Bookings', 'checks' => 'Before you go', _ => 'Plan' },
            day: int.tryParse(state.uri.queryParameters['day'] ?? ''),
            ask: state.uri.queryParameters['ask'],
            add: state.uri.queryParameters['add'] == '1',
          ),
        ),
        routes: [
          GoRoute(path: 'view', parentNavigatorKey: _rootKey, builder: (_, state) => ItineraryView(planId: state.pathParameters['id']!, day: int.tryParse(state.uri.queryParameters['day'] ?? '') ?? 0)),
          GoRoute(path: 'today', parentNavigatorKey: _rootKey, builder: (_, state) => TodayScreen(planId: state.pathParameters['id']!)),
          GoRoute(path: 'help', parentNavigatorKey: _rootKey, builder: (_, state) => TripHelpScreen(planId: state.pathParameters['id']!)),
          GoRoute(path: 'journal/write', parentNavigatorKey: _rootKey, builder: (_, state) => JournalWriterScreen(planId: state.pathParameters['id']!)),
          GoRoute(path: 'journal', parentNavigatorKey: _rootKey, builder: (_, state) => JournalScreen(planId: state.pathParameters['id']!)),
          GoRoute(path: 'recap', parentNavigatorKey: _rootKey, builder: (_, state) => RecapScreen(planId: state.pathParameters['id']!)),
          GoRoute(path: 'close/:day', parentNavigatorKey: _rootKey, builder: (_, state) => CloseDayScreen(planId: state.pathParameters['id']!, day: int.tryParse(state.pathParameters['day'] ?? '') ?? 1)),
          GoRoute(path: 'packing', parentNavigatorKey: _rootKey, builder: (_, state) => PackingScreen(planId: state.pathParameters['id']!)),
        ],
      ),
      // Invite links: travelhues://open/trips/join/CODE
      GoRoute(
        path: '/trips/join/:code',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => JoinTripScreen(code: state.pathParameters['code']!),
      ),
      GoRoute(path: '/trips/add', parentNavigatorKey: _rootKey, builder: (_, _) => const AddSharedScreen()),
      // Creators' videos, full screen.
      GoRoute(
        path: '/watch',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => WatchScreen(
          country: state.uri.queryParameters['country'] ?? '',
          start: state.uri.queryParameters['start'] ?? '',
        ),
      ),
      GoRoute(path: '/pro', parentNavigatorKey: _rootKey, builder: (_, _) => const ProScreen()),
      // Bookings from emails people forwarded.
      GoRoute(path: '/found', parentNavigatorKey: _rootKey, builder: (_, _) => const FoundBookingsScreen()),
      GoRoute(
        path: '/found/:id',
        parentNavigatorKey: _rootKey,
        builder: (_, state) {
          final id = state.pathParameters['id']!;
          // Another email is another page, also when one is open.
          return Seen(key: ValueKey(id), topic: 'found:$id', child: FoundBookingScreen(id: id, planId: state.uri.queryParameters['plan'] ?? ''));
        },
      ),
      GoRoute(
        path: '/t/:id',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => Seen(topic: 'template:${state.pathParameters['id']}', child: TemplateScreen(id: state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/t/:id/notes/:note',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => TripNoteScreen(tripId: state.pathParameters['id']!, noteId: state.pathParameters['note']!),
      ),
      // Creator studio screens outside the tabs.
      GoRoute(
        path: '/creator/setup',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => CreatorSetupScreen(start: state.uri.queryParameters['step'] ?? ''),
      ),
      GoRoute(
        path: '/creator/videos',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => StudioVideosScreen(
          tripId: state.uri.queryParameters['trip'] ?? '',
          add: state.uri.queryParameters['add'] == '1',
        ),
      ),
      GoRoute(path: '/creator/services', parentNavigatorKey: _rootKey, builder: (_, _) => const ServicesScreen()),
      GoRoute(path: '/creator/hours', parentNavigatorKey: _rootKey, builder: (_, _) => const HoursScreen()),
      // The bell on Home and in the studio.
      GoRoute(path: '/notifications', parentNavigatorKey: _rootKey, builder: (_, _) => const NotificationsScreen()),
      // Bookings between a traveler and a creator; both sides open the same page.
      GoRoute(path: '/orders', parentNavigatorKey: _rootKey, builder: (_, _) => const OrdersScreen()),
      GoRoute(path: '/orders/ask', parentNavigatorKey: _rootKey, builder: (_, _) => const AskCreatorScreen()),
      GoRoute(
        path: '/orders/:id',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => Seen(topic: 'order:${state.pathParameters['id']}', child: OrderScreen(id: state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/creator/promo',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => PromoGroupScreen(
          group: state.uri.queryParameters['group'] ?? '',
          item: state.uri.queryParameters['item'] ?? '',
        ),
      ),
      // The travellers' planner, for a trip to publish.
      GoRoute(
        path: '/creator/build',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const NewTripScreen(forCreator: true),
        routes: [
          GoRoute(path: 'ai', parentNavigatorKey: _rootKey, builder: (_, _) => const AiPlanScreen(forCreator: true)),
        ],
      ),
      GoRoute(
        path: '/creator/trips/:id/publish',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => PublishTripScreen(id: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/creator/trips/:id/note',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => NoteFormScreen(tripId: state.pathParameters['id']!, noteId: state.uri.queryParameters['id'] ?? ''),
      ),
      GoRoute(
        path: '/creator/group',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => GroupFormScreen(tripId: state.uri.queryParameters['trip'] ?? ''),
      ),
      GoRoute(
        path: '/creator/groups/:id',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => GroupManageScreen(id: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/creator/trips/:id',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => Seen(topic: 'template:${state.pathParameters['id']}', child: StudioTripScreen(id: state.pathParameters['id']!)),
      ),
      GoRoute(path: '/help', parentNavigatorKey: _rootKey, builder: (_, state) => HelpScreen(tab: state.uri.queryParameters['tab'] ?? 'Niya')),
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
              GoRoute(path: '/', builder: (_, _) => const PlannerHomeScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/discover',
                builder: (_, state) => DiscoverScreen(
                  tab: state.uri.queryParameters['tab'] ?? '',
                  query: state.uri.queryParameters['q'] ?? '',
                  source: state.uri.queryParameters['source'] ?? '',
                  country: state.uri.queryParameters['country'] ?? '',
                ),
              ),
              // Two earlier pages; Discover does both now.
              GoRoute(path: '/explore', redirect: (_, _) => '/discover'),
              GoRoute(
                path: '/search',
                redirect: (_, state) => Uri(
                  path: '/discover',
                  queryParameters: {'q': ?state.uri.queryParameters['q']},
                ).toString().replaceFirst(RegExp(r'\?$'), ''),
              ),
              GoRoute(path: '/hues', builder: (_, _) => const HuesScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/trips', builder: (_, _) => const TripsTabScreen()),
              GoRoute(path: '/plans', builder: (_, _) => const PlansHomeScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/me', builder: (_, _) => const MeScreen()),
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
              GoRoute(path: '/storefront', builder: (_, _) => const StudioHomeScreen()),
              GoRoute(path: '/creator-account', builder: (_, _) => const CreatorAccountScreen()),
              GoRoute(path: '/creator/earn', builder: (_, _) => const StudioEarnScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/creator/inbox',
                builder: (_, state) => StudioInboxScreen(tab: state.uri.queryParameters['tab'] ?? ''),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/creator/create', builder: (_, _) => const StudioCreateScreen()),
              GoRoute(path: '/studio', builder: (_, _) => const StudioScreen()),
              GoRoute(path: '/storefront/new', builder: (_, _) => const CreateHubScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/creator/trips', builder: (_, _) => const StudioTripsScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/creator/shop',
                builder: (_, state) => StudioShopScreen(
                  tab: state.uri.queryParameters['tab'] ?? 'Storefront',
                  add: state.uri.queryParameters['add'] == '1',
                ),
              ),
              GoRoute(path: '/storefront/profile', builder: (_, _) => const _OwnStorefront()),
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
    if (creator && role == SessionRole.traveler) {
      // A notice or a link led to a creator's tab while on the traveller side.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final at = GoRouter.of(context).routerDelegate.currentConfiguration.uri.path;
        if (_isCreatorPath(at)) ref.read(sessionProvider.notifier).openSide(SessionRole.tcc).ignore();
      });
    }

    // Who waits for this creator is always in sight, and always up to date.
    if (isTcc) ref.watch(orderLiveProvider);
    final waiting = isTcc ? (ref.watch(creatorOrdersProvider).value ?? const []).where(needsMe).length : 0;
    final creatorItems = [
      const PillNavItem(label: 'Home', icon: NavGlyph.home),
      PillNavItem(label: 'Inbox', icon: NavGlyph.inbox, count: waiting),
      const PillNavItem(label: 'Trips', icon: NavGlyph.route),
      const PillNavItem(label: 'Shop', icon: NavGlyph.shop),
    ];
    const travelerItems = [
      PillNavItem(label: 'Home', icon: NavGlyph.home),
      PillNavItem(label: 'Discover', icon: NavGlyph.discover),
      PillNavItem(label: 'Trips', icon: NavGlyph.trips),
      PillNavItem(label: 'Me', icon: NavGlyph.me),
    ];

    // The creator's red button is their Create page, the third branch.
    const create = 2;
    final paths = isTcc
        ? const ['/storefront', '/creator/inbox', '/creator/create', '/creator/trips', '/creator/shop']
        : const ['/', '/discover', '/trips', '/me'];
    final at = navigationShell.currentIndex;

    void goTo(int branch) => creator == isTcc
        ? navigationShell.goBranch(branch, initialLocation: branch == at)
        : context.go(paths[branch]);

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: PillNav(
        items: isTcc ? creatorItems : travelerItems,
        index: !isTcc
            ? at.clamp(0, 3)
            : at == create
            ? -1
            : at > create
            ? at - 1
            : at,
        onSelected: (i) => goTo(isTcc && i >= create ? i + 1 : i),
        action: isTcc
            ? const PillNavItem(label: 'Create', icon: NavGlyph.plus)
            : const PillNavItem(label: 'Plan', icon: NavGlyph.plus),
        actionOn: isTcc && at == create,
        onAction: () => isTcc ? goTo(create) : showStartSheet(context),
      ),
    );
  }
}

class _SessionRefresh extends ChangeNotifier {
  _SessionRefresh(this._ref) {
    _ref.listen(sessionProvider, (_, _) => notifyListeners());
    _ref.listen(introSeenProvider, (_, _) => notifyListeners());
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
