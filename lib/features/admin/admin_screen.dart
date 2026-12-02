import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/env.dart';
import '../../core/theme.dart';
import '../../shared/models/people.dart';
import '../../shared/models/person.dart';
import '../../shared/people_repository.dart';
import '../../shared/widgets/motion.dart';
import '../auth/auth_repository.dart';

final waitlistProvider = FutureProvider.autoDispose<List<WaitlistEntry>>((ref) {
  return ref.watch(peopleRepositoryProvider).loadWaitlist();
});

final invitesProvider = FutureProvider.autoDispose<List<CreatorInvite>>((ref) {
  return ref.watch(peopleRepositoryProvider).loadInvites();
});

String _inviteLink(CreatorInvite invite) =>
    invite.url.isNotEmpty ? invite.url : '${AppEnv.webBaseUrl}/join/${invite.token}';

/// Desk for reviewing creator requests and issuing invite links.
class AdminScreen extends ConsumerStatefulWidget {
  const AdminScreen({super.key});

  @override
  ConsumerState<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends ConsumerState<AdminScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pending = ref
            .watch(waitlistProvider)
            .value
            ?.where((e) => e.status == 'pending')
            .length ??
        0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Desk'),
        actions: [
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => ref.read(authRepositoryProvider).logout(),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: ThColors.primary,
          labelColor: ThColors.foreground,
          tabs: [
            Tab(text: pending > 0 ? 'Requests ($pending)' : 'Requests'),
            const Tab(text: 'Invites'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [_RequestsTab(), _InvitesTab()],
      ),
    );
  }
}

void _copy(BuildContext context, String text, [String message = 'Link copied']) {
  Clipboard.setData(ClipboardData(text: text));
  HapticFeedback.selectionClick();
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

// ─────────────────────────────── Requests ───────────────────────────────────

class _RequestsTab extends ConsumerStatefulWidget {
  const _RequestsTab();

  @override
  ConsumerState<_RequestsTab> createState() => _RequestsTabState();
}

class _RequestsTabState extends ConsumerState<_RequestsTab> {
  var _filter = 'pending';
  final _busy = <String>{};

  Future<void> _decide(WaitlistEntry entry, String status) async {
    setState(() => _busy.add(entry.id));
    final repo = ref.read(peopleRepositoryProvider);
    try {
      await repo.setWaitlistStatus(entry.id, status);
      if (status == 'accepted') {
        final invite = await repo.createInvite(waitlistId: entry.id);
        ref.invalidate(invitesProvider);
        if (mounted) {
          await _showInvite(context, entry.name, invite);
        }
      }
      ref.invalidate(waitlistProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(apiErrorMessage(e, 'Could not update the request'))));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(entry.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(waitlistProvider);
    return entries.when(
      loading: () => const ThLoading(rows: 3),
      error: (e, _) => ThEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load requests',
        message: apiErrorMessage(e),
        action: FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
          onPressed: () => ref.invalidate(waitlistProvider),
          child: const Text('Try again'),
        ),
      ),
      data: (all) {
        final shown = all.where((e) => e.status == _filter).toList();
        return Column(
          children: [
            SizedBox(
              height: 56,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                children: [
                  for (final status in const ['pending', 'accepted', 'declined'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(
                          '${status[0].toUpperCase()}${status.substring(1)} · '
                          '${all.where((e) => e.status == status).length}',
                        ),
                        selected: _filter == status,
                        onSelected: (_) => setState(() => _filter = status),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: shown.isEmpty
                  ? ThEmptyState(
                      icon: Icons.inbox_outlined,
                      title: 'Nothing $_filter',
                      message: _filter == 'pending'
                          ? 'New creator requests will land here.'
                          : 'No requests with this status yet.',
                    )
                  : RefreshIndicator(
                      onRefresh: () async => ref.invalidate(waitlistProvider),
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                        itemCount: shown.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, i) => FadeSlideIn.index(
                          i,
                          child: _RequestCard(
                            entry: shown[i],
                            busy: _busy.contains(shown[i].id),
                            onAccept: () => _decide(shown[i], 'accepted'),
                            onDecline: () => _decide(shown[i], 'declined'),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.entry,
    required this.busy,
    required this.onAccept,
    required this.onDecline,
  });

  final WaitlistEntry entry;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: ThMotion.medium,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ThColors.card,
        borderRadius: BorderRadius.circular(22),
        boxShadow: ThShadows.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  entry.name.isEmpty ? 'Unnamed' : entry.name,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ),
              if (entry.handle.isNotEmpty)
                Text('@${entry.handle}', style: const TextStyle(color: ThColors.muted)),
            ],
          ),
          if (entry.country.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(entry.country, style: const TextStyle(color: ThColors.muted, fontSize: 13)),
          ],
          if (entry.bio.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(entry.bio, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(height: 1.45)),
          ],
          if (entry.socials.isNotEmpty || entry.hobbies.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in entry.socials) _Pill(_social(s), strong: true),
                for (final h in entry.hobbies) _Pill(h),
              ],
            ),
          ],
          if (entry.status == 'pending') ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                    onPressed: busy ? null : onDecline,
                    child: const Text('Decline'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                    onPressed: busy ? null : onAccept,
                    child: AnimatedSwitcher(
                      duration: ThMotion.fast,
                      child: busy
                          ? const SizedBox(
                              key: ValueKey('busy'),
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Accept + invite', key: ValueKey('label')),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, {this.strong = false});

  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: strong ? ThColors.primary.withValues(alpha: 0.1) : ThColors.border.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: strong ? ThColors.primary : ThColors.foreground,
        ),
      ),
    );
  }
}

Future<void> _showInvite(BuildContext context, String name, CreatorInvite invite) {
  final link = _inviteLink(invite);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: ThColors.primary),
              SizedBox(width: 8),
              Text('Invite ready', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Send this link to ${name.isEmpty ? 'the creator' : name}. It works once and expires in 7 days.',
            style: const TextStyle(color: ThColors.muted, height: 1.45),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: ThColors.background,
              borderRadius: BorderRadius.circular(16),
            ),
            child: SelectableText(link, style: const TextStyle(fontSize: 13)),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () {
              _copy(context, link);
              Navigator.of(sheet).pop();
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copy link'),
          ),
        ],
      ),
    ),
  );
}

// ─────────────────────────────── Invites ────────────────────────────────────

class _InvitesTab extends ConsumerWidget {
  const _InvitesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invites = ref.watch(invitesProvider);
    return invites.when(
      loading: () => const ThLoading(rows: 3),
      error: (e, _) => ThEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load invites',
        message: apiErrorMessage(e),
        action: FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
          onPressed: () => ref.invalidate(invitesProvider),
          child: const Text('Try again'),
        ),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const ThEmptyState(
            icon: Icons.link_off_rounded,
            title: 'No invites yet',
            message: 'Accept a request and its invite link will show up here.',
          );
        }
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(invitesProvider),
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final invite = list[i];
              final state = invite.used
                  ? 'Used'
                  : invite.expired
                      ? 'Expired'
                      : 'Open';
              final open = state == 'Open';
              return FadeSlideIn.index(
                i,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  decoration: BoxDecoration(
                    color: ThColors.card,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: ThShadows.soft,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                _Pill(state, strong: open),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Expires ${_shortDate(invite.expiresAt)}',
                                    style: const TextStyle(color: ThColors.muted, fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _inviteLink(invite),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      if (open) ...[
                        IconButton(
                          tooltip: 'Copy link',
                          icon: const Icon(Icons.copy_rounded, size: 20),
                          onPressed: () => _copy(context, _inviteLink(invite)),
                        ),
                        IconButton(
                          tooltip: 'Revoke',
                          icon: const Icon(Icons.block_rounded, size: 20, color: ThColors.primary),
                          onPressed: () => _revoke(context, ref, invite),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _revoke(BuildContext context, WidgetRef ref, CreatorInvite invite) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Revoke this invite?'),
        content: const Text('The link stops working immediately.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.of(dialog).pop(true), child: const Text('Revoke')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(peopleRepositoryProvider).revokeInvite(invite.token);
      ref.invalidate(invitesProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(apiErrorMessage(e, 'Could not revoke the invite'))));
      }
    }
  }
}

String _shortDate(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '—';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${months[d.month - 1]}';
}

String _social(SocialLink link) {
  final url = link.url.replaceFirst(RegExp(r'^https?://(www\.)?'), '');
  return url.isEmpty ? link.platform : url;
}
