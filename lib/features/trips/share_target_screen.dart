import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../shared/models/story.dart';
import '../../shared/widgets/motion.dart';
import '../onboarding/quiz/onboarding_routing.dart';
import '../onboarding/quiz/share_fast_path.dart';
import '../studio/studio_kit.dart';
import '../studio/studio_providers.dart';
import 'trip_repository.dart';

/// Picks a trip for a link shared in from another app, or pasted here.
class ShareTargetScreen extends ConsumerStatefulWidget {
  const ShareTargetScreen({super.key, required this.text});

  final String text;

  @override
  ConsumerState<ShareTargetScreen> createState() => _ShareTargetScreenState();
}

class _ShareTargetScreenState extends ConsumerState<ShareTargetScreen> {
  late final TextEditingController _url = TextEditingController(text: _firstUrl(widget.text));
  var _pending = false;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _save(Story story) async {
    final url = _url.text.trim();
    if (url.isEmpty) return;
    setState(() => _pending = true);
    try {
      await ref.read(tripRepositoryProvider).addInbox(story.slug, url: url);
      if (!mounted) return;
      context.go('/plans/${story.slug}/inbox');
    } catch (e) {
      if (mounted) {
        setState(() => _pending = false);
        showNote(context, apiErrorMessage(e, 'Could not save that link'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).value;
    final trips = ref.watch(myStoriesProvider);
    if (session != null && trips.isLoading) {
      return const Scaffold(body: ThLoading(rows: 3));
    }
    if (session != null && trips.hasError) {
      return Scaffold(
        appBar: AppBar(title: const Text('Save to a trip')),
        body: ThEmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load trips',
          message: apiErrorMessage(trips.error!),
        ),
      );
    }
    final open = (trips.asData?.value ?? const <Story>[])
        .where((story) => story.collab != null || story.creator.username.isNotEmpty)
        .toList();
    if (shareTargetMode(text: widget.text, tripCount: open.length) == ShareTargetMode.fastPath) {
      return ShareFastPath(text: widget.text);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Save to a trip')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: TextField(
              controller: _url,
              decoration: const InputDecoration(labelText: 'Link'),
            ),
          ),
          Expanded(
            child: open.isEmpty
                ? ThEmptyState(
                    icon: Icons.luggage_outlined,
                    title: 'No trips yet',
                    action: FilledButton(
                      onPressed: () => context.go('/plans/new'),
                      child: const Text('New trip'),
                    ),
                  )
                : ListView.builder(
                    itemCount: open.length,
                    itemBuilder: (context, index) {
                      final story = open[index];
                      return ListTile(
                        title: Text(story.title),
                        subtitle: Text(story.destination.name),
                        enabled: !_pending,
                        onTap: () => _save(story),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

String _firstUrl(String text) {
  final match = RegExp(r'https?://\S+').firstMatch(text);
  return match?.group(0) ?? text.trim();
}
