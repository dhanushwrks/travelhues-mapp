import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/widgets/motion.dart';
import '../studio/studio_kit.dart';
import '../studio/studio_providers.dart';
import 'trip_models.dart';
import 'trip_repository.dart';
import 'trip_widgets.dart';

/// Who is on the trip, with their roles. The owner invites friends by
/// username and sets what each can do.
class TravellersScreen extends ConsumerWidget {
  const TravellersScreen({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(tripInfoProvider(slug));
    final username = ref.watch(sessionProvider).value?.username ?? '';

    return Scaffold(
      appBar: AppBar(title: const Text('Travellers')),
      body: async.when(
        loading: () => const ThLoading(rows: 3),
        error: (e, _) => ThEmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load travellers',
          message: apiErrorMessage(e),
          action: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
            onPressed: () => ref.invalidate(tripInfoProvider(slug)),
            child: const Text('Try again'),
          ),
        ),
        data: (info) {
          final self = me(info, username);
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
            children: [
              Text(
                '${info.members.length} of ${info.maxMembers} travellers on ${info.title}',
                style: const TextStyle(color: ThColors.muted, height: 1.45),
              ),
              const SizedBox(height: 16),
              for (final (i, member) in info.members.indexed)
                FadeSlideIn.index(
                  i,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _MemberRow(
                      member: member,
                      isMe: member.userId == self?.userId,
                      onTap: info.isOwner && member.role != TripRole.owner
                          ? () => _manage(context, ref, info, member)
                          : null,
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              if (info.canInvite)
                PendingButton(
                  label: 'Add a friend',
                  icon: Icons.person_add_alt_1_rounded,
                  pending: false,
                  onPressed: () => _invite(context, ref, info),
                )
              else if (info.isOwner)
                const Text(
                  'This trip is full. Remove someone to make room.',
                  style: TextStyle(color: ThColors.muted),
                ),
              const FormSection('What each role can do'),
              for (final role in TripRole.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 78, child: Align(alignment: Alignment.centerLeft, child: RoleChip(role))),
                      Expanded(
                        child: Text(role.blurb, style: const TextStyle(color: ThColors.muted, height: 1.4)),
                      ),
                    ],
                  ),
                ),
              if (!info.isOwner) ...[
                const SizedBox(height: 20),
                OutlinedButton(
                  onPressed: () => _leave(context, ref, info),
                  child: const Text('Leave this trip'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  void _changed(WidgetRef ref) {
    ref.invalidate(tripInfoProvider(slug));
    ref.invalidate(myStoriesProvider);
  }

  Future<void> _invite(BuildContext context, WidgetRef ref, TripInfo info) async {
    final result = await showModalBottomSheet<(String, TripRole)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _InviteSheet(),
    );
    if (result == null || !context.mounted) return;
    try {
      await ref.read(tripRepositoryProvider).addMember(slug, username: result.$1, role: result.$2);
      _changed(ref);
      if (context.mounted) showNote(context, '@${result.$1} added');
    } catch (e) {
      if (context.mounted) showNote(context, apiErrorMessage(e, 'Could not add them'));
    }
  }

  Future<void> _manage(BuildContext context, WidgetRef ref, TripInfo info, TripMember member) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(member.displayName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
              Text('@${member.username}', style: const TextStyle(color: ThColors.muted)),
              const SizedBox(height: 8),
              for (final role in [TripRole.editor, TripRole.viewer])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(member.role == role ? Icons.radio_button_checked : Icons.radio_button_off,
                      color: member.role == role ? ThColors.primary : ThColors.muted),
                  title: Text(role.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(role.blurb),
                  onTap: () => Navigator.of(sheet).pop(role.name),
                ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.person_remove_outlined, color: ThColors.primary),
                title: const Text('Remove from trip', style: TextStyle(color: ThColors.primary, fontWeight: FontWeight.w600)),
                onTap: () => Navigator.of(sheet).pop('remove'),
              ),
            ],
          ),
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    final repo = ref.read(tripRepositoryProvider);
    try {
      if (action == 'remove') {
        await repo.removeMember(slug, member.userId);
      } else if (action != member.role.name) {
        await repo.setRole(slug, member.userId, tripRoleFrom(action));
      } else {
        return;
      }
      _changed(ref);
    } catch (e) {
      if (context.mounted) showNote(context, apiErrorMessage(e, 'Could not update that'));
    }
  }

  Future<void> _leave(BuildContext context, WidgetRef ref, TripInfo info) async {
    final self = me(info, ref.read(sessionProvider).value?.username ?? '');
    if (self == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Leave this trip?'),
        content: const Text('You will lose access to its plans, reservations, and expenses.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Stay')),
          TextButton(onPressed: () => Navigator.of(dialog).pop(true), child: const Text('Leave')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(tripRepositoryProvider).removeMember(slug, self.userId);
      ref.invalidate(myStoriesProvider);
      if (context.mounted) context.go('/plans');
    } catch (e) {
      if (context.mounted) showNote(context, apiErrorMessage(e, 'Could not leave'));
    }
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.isMe, required this.onTap});

  final TripMember member;
  final bool isMe;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = TripCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          TravellerAvatar(member: member, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(isMe ? '${member.displayName} (you)' : member.displayName,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                if (member.username.isNotEmpty)
                  Text('@${member.username}', style: const TextStyle(color: ThColors.muted, fontSize: 13)),
              ],
            ),
          ),
          RoleChip(member.role),
          if (onTap != null) const Icon(Icons.chevron_right_rounded, color: ThColors.muted),
        ],
      ),
    );
    return onTap == null ? row : Pressable(onTap: onTap, child: row);
  }
}

class _InviteSheet extends StatefulWidget {
  const _InviteSheet();

  @override
  State<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends State<_InviteSheet> {
  final _username = TextEditingController();
  var _role = TripRole.editor;
  var _error = '';

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  void _submit() {
    final handle = _username.text.trim().replaceFirst('@', '').toLowerCase();
    if (handle.isEmpty) {
      setState(() => _error = 'Enter their username');
      return;
    }
    Navigator.of(context).pop((handle, _role));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Add a friend', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            const SizedBox(height: 4),
            const Text(
              'They need a Travelhues traveller account. Ask for their @username.',
              style: TextStyle(color: ThColors.muted, height: 1.4),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _username,
              autofocus: true,
              autocorrect: false,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(labelText: 'Username', prefixText: '@'),
            ),
            const SizedBox(height: 14),
            SegmentedButton<TripRole>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: TripRole.editor, label: Text('Editor'), icon: Icon(Icons.edit_outlined)),
                ButtonSegment(value: TripRole.viewer, label: Text('Viewer'), icon: Icon(Icons.visibility_outlined)),
              ],
              selected: {_role},
              onSelectionChanged: (v) => setState(() => _role = v.first),
            ),
            const SizedBox(height: 8),
            Text(_role.blurb, style: const TextStyle(color: ThColors.muted, fontSize: 13)),
            AnimatedMessage(message: _error),
            const SizedBox(height: 16),
            PendingButton(label: 'Add to trip', onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
