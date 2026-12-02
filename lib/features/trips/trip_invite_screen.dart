import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/widgets/motion.dart';
import 'trip_repository.dart';

/// Accepts a trip invite. A friend can open this before they have an account:
/// the trip name is public, and sign-up returns here to join.
class TripInviteScreen extends ConsumerStatefulWidget {
  const TripInviteScreen({super.key, required this.token});

  final String token;

  @override
  ConsumerState<TripInviteScreen> createState() => _TripInviteScreenState();
}

class _TripInviteScreenState extends ConsumerState<TripInviteScreen> {
  var _pending = false;
  var _error = '';

  String get _returnPath => '/trip-invite/${widget.token}';

  void _account(String path) {
    context.push('$path?next=${Uri.encodeComponent(_returnPath)}');
  }

  Future<void> _join() async {
    final session = ref.read(sessionProvider).value;
    if (session == null) {
      _account('/signup');
      return;
    }
    setState(() {
      _pending = true;
      _error = '';
    });
    try {
      final slug = await ref.read(tripRepositoryProvider).acceptInvite(widget.token);
      if (!mounted) return;
      context.go('/plans/$slug');
    } catch (e) {
      if (mounted) {
        setState(() {
          _pending = false;
          _error = apiErrorMessage(e, 'Could not join that trip');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).value;
    final preview = ref.watch(_previewProvider((token: widget.token, signedIn: session != null)));
    return Scaffold(
      appBar: AppBar(title: const Text('Trip invite')),
      body: preview.when(
        loading: () => const ThLoading(rows: 2),
        error: (e, _) => ThEmptyState(
          icon: Icons.link_off_rounded,
          title: 'Invite not found',
          message: apiErrorMessage(e),
        ),
        data: (item) {
          final blocked = item.expired || item.full;
          return Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FadeSlideIn(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: ThColors.card,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: ThShadows.soft,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('YOU ARE INVITED', style: TextStyle(color: ThColors.primary, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
                        const SizedBox(height: 8),
                        Text(item.title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        Text(
                          [
                            if (item.destination.isNotEmpty) item.destination,
                            item.role == 'editor' ? 'You can edit the trip' : 'You can view the trip',
                          ].join(' · '),
                          style: const TextStyle(color: ThColors.muted, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                if (item.alreadyMember)
                  const Text('You are already on this trip.')
                else if (item.expired)
                  const Text('This invite has expired or was already used. Ask for a new link.')
                else if (item.full)
                  const Text('This trip is already full.')
                else if (session == null) ...[
                  const Text(
                    'Create a traveller account to join. You will come straight back to this invite.',
                    style: TextStyle(color: ThColors.muted, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  PendingButton(label: 'Create account', pending: false, onPressed: () => _account('/signup')),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => _account('/login/user'),
                    child: const Text('I already have an account'),
                  ),
                ] else
                  PendingButton(label: 'Join trip', pendingLabel: 'Joining', pending: _pending, onPressed: blocked ? null : _join),
                if (_error.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(_error, style: const TextStyle(color: ThColors.primary)),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

final _previewProvider = FutureProvider.autoDispose.family<TripInvitePreview, ({String token, bool signedIn})>((ref, key) {
  final repo = ref.watch(tripRepositoryProvider);
  if (!key.signedIn) return repo.inviteCard(key.token);
  return repo.previewInvite(key.token);
});
