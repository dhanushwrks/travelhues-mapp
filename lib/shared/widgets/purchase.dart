import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../features/studio/studio_repository.dart';
import 'motion.dart';

/// Opens the unlock sheet for a paid find, plan or blog. Resolves to `true`
/// when the item was unlocked. [kind] is `spot`, `itinerary` or `blog`.
Future<bool> showPurchaseSheet(
  BuildContext context,
  WidgetRef ref, {
  required String storySlug,
  required String kind,
  required String itemId,
  required String title,
  required int priceInr,
}) async {
  final session = ref.read(sessionProvider).value;
  if (session == null) {
    context.push('/login/user');
    return false;
  }
  if (session.role != SessionRole.traveler) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Travelers unlock paid content')));
    return false;
  }
  final done = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _PurchaseSheet(
      storySlug: storySlug,
      kind: kind,
      itemId: itemId,
      title: title,
      priceInr: priceInr,
    ),
  );
  return done == true;
}

class _PurchaseSheet extends ConsumerStatefulWidget {
  const _PurchaseSheet({
    required this.storySlug,
    required this.kind,
    required this.itemId,
    required this.title,
    required this.priceInr,
  });

  final String storySlug;
  final String kind;
  final String itemId;
  final String title;
  final int priceInr;

  @override
  ConsumerState<_PurchaseSheet> createState() => _PurchaseSheetState();
}

class _PurchaseSheetState extends ConsumerState<_PurchaseSheet> {
  var _pending = false;
  var _error = '';

  Future<void> _buy() async {
    setState(() {
      _pending = true;
      _error = '';
    });
    try {
      await ref.read(studioRepositoryProvider).purchase(
            storySlug: widget.storySlug,
            kind: widget.kind,
            itemId: widget.itemId,
          );
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _pending = false;
          _error = apiErrorMessage(e, 'Could not complete the purchase');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final noun = switch (widget.kind) {
      'itinerary' => 'plan',
      'blog' => 'blog',
      _ => 'find',
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewPaddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: ThColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.lock_open_rounded, color: ThColors.primary, size: 30),
          ),
          const SizedBox(height: 16),
          Text(
            'Unlock this $noun',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: const TextStyle(color: ThColors.muted, height: 1.4),
          ),
          const SizedBox(height: 18),
          Text(
            formatInr(widget.priceInr),
            style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.5),
          ),
          const Text('One time, yours to keep', style: TextStyle(color: ThColors.muted, fontSize: 13)),
          const SizedBox(height: 18),
          AnimatedMessage(message: _error),
          if (_error.isNotEmpty) const SizedBox(height: 10),
          PendingButton(
            label: 'Unlock for ${formatInr(widget.priceInr)}',
            pendingLabel: 'Unlocking',
            pending: _pending,
            onPressed: _buy,
          ),
          TextButton(
            onPressed: _pending ? null : () => Navigator.of(context).pop(false),
            child: const Text('Not now'),
          ),
        ],
      ),
    );
  }
}

/// Full-page placeholder for a paid item the traveler has not unlocked.
class LockedGate extends StatelessWidget {
  const LockedGate({
    super.key,
    required this.title,
    required this.priceInr,
    required this.noun,
    required this.onUnlock,
  });

  final String title;
  final int priceInr;
  final String noun;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    return ThEmptyState(
      icon: Icons.lock_outline_rounded,
      title: title,
      message: 'This $noun is for travelers who unlock it.',
      action: FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(220, 52)),
        onPressed: onUnlock,
        child: Text('Unlock for ${formatInr(priceInr)}'),
      ),
    );
  }
}
