import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../features/auth/auth_repository.dart';
import '../../shared/content_repository.dart';
import '../../shared/models/person.dart';

final meProvider = FutureProvider<Person?>((ref) async {
  final session = ref.watch(sessionProvider).value;
  if (session == null) return null;
  return ref.watch(contentRepositoryProvider).loadMe();
});

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    if (session == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Sign in to manage your profile and saved marks.'),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.push('/login'),
                  child: const Text('Sign in'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final meAsync = ref.watch(meProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          TextButton(
            onPressed: () async {
              await ref.read(authRepositoryProvider).logout();
              if (context.mounted) context.go('/login');
            },
            child: const Text('Sign out'),
          ),
        ],
      ),
      body: meAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(apiErrorMessage(e))),
        data: (person) {
          final name = person?.displayName.isNotEmpty == true
              ? person!.displayName
              : session.displayName;
          final username = person?.username.isNotEmpty == true
              ? person!.username
              : session.username;
          final avatar = person?.avatarUrl ?? '';
          final role = person?.role ?? sessionRoleToString(session.role);

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 36,
                    backgroundImage: avatar.isEmpty
                        ? null
                        : CachedNetworkImageProvider(mediaUrl(avatar)),
                    child: avatar.isEmpty
                        ? Text(name.isEmpty ? '?' : name[0].toUpperCase())
                        : null,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: Theme.of(context).textTheme.titleLarge),
                        if (username.isNotEmpty)
                          Text('@$username', style: const TextStyle(color: ThColors.muted)),
                        Text(
                          role.toUpperCase(),
                          style: const TextStyle(
                            color: ThColors.primary,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (person?.bio.isNotEmpty == true) ...[
                const SizedBox(height: 16),
                Text(person!.bio),
              ],
              if (person?.homeAirport.isNotEmpty == true) ...[
                const SizedBox(height: 12),
                Text('Home airport: ${person!.homeAirport.toUpperCase()}'),
              ],
              const SizedBox(height: 24),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.bookmark_outline),
                title: const Text('Saved'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/account/saved'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Edit profile'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/account/edit'),
              ),
              if (session.role == SessionRole.tcc)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.storefront_outlined),
                  title: const Text('Open storefront home'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.go('/storefront'),
                ),
              if (session.role == SessionRole.admin)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.admin_panel_settings_outlined),
                  title: const Text('Open admin'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.go('/admin'),
                ),
            ],
          );
        },
      ),
    );
  }
}
