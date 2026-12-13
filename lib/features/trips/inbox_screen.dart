import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../shared/widgets/motion.dart';
import '../onboarding/onboarding_kit.dart';
import '../studio/studio_kit.dart';
import '../studio/studio_providers.dart';
import 'trip_repository.dart';
import 'trip_widgets.dart';

final inboxProvider = FutureProvider.autoDispose.family<List<TripInboxItem>, String>((ref, slug) {
  return ref.watch(tripRepositoryProvider).inbox(slug);
});

/// Shared links, reels and posts for one trip.
class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen> {
  final _url = TextEditingController();
  final _note = TextEditingController();
  var _pending = false;

  @override
  void dispose() {
    _url.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final url = _url.text.trim();
    if (url.isEmpty) return;
    setState(() => _pending = true);
    try {
      await ref.read(tripRepositoryProvider).addInbox(widget.slug, url: url, note: _note.text.trim());
      _url.clear();
      _note.clear();
      ref.invalidate(inboxProvider(widget.slug));
    } catch (e) {
      if (mounted) showNote(context, apiErrorMessage(e, 'Could not save that link'));
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  Future<void> _place(TripInboxItem item) async {
    final known = ref.read(tripInfoProvider(widget.slug)).asData?.value.details?.days ?? 0;
    final count = inboxDayCount(known);
    final day = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add to which day?'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              const Text('Day 1 is the first day of the trip. A plan is created if you do not have one yet.'),
              const SizedBox(height: 8),
              for (var i = 0; i < count; i++)
                ListTile(
                  title: Text('Day ${i + 1}'),
                  onTap: () => Navigator.pop(context, i),
                ),
            ],
          ),
        ),
      ),
    );
    if (day == null) return;
    try {
      await ref.read(tripRepositoryProvider).placeInbox(widget.slug, item.id, day);
      refreshStudio(ref);
      ref.invalidate(inboxProvider(widget.slug));
      if (mounted) showNote(context, 'Added to day ${day + 1}');
    } catch (e) {
      if (mounted) showNote(context, apiErrorMessage(e, 'Could not add that'));
    }
  }

  Future<void> _find(TripInboxItem item) async {
    try {
      final title = await ref.read(tripRepositoryProvider).findFromInbox(widget.slug, item.id);
      refreshStudio(ref);
      if (mounted) showNote(context, title.isEmpty ? 'Saved as a find' : 'Saved “$title” as a find');
    } catch (e) {
      if (mounted) showNote(context, apiErrorMessage(e, 'Could not save that'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(inboxProvider(widget.slug));
    return Scaffold(
      appBar: AppBar(title: const Text('Shared links')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Column(
              children: [
                StepField(controller: _url, label: 'Instagram or any link', hint: 'https://', autofocus: false),
                const SizedBox(height: 8),
                StepField(controller: _note, label: 'Note (optional)', autofocus: false),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(onPressed: _pending ? null : _add, child: const Text('Save link')),
                ),
              ],
            ),
          ),
          Expanded(
            child: async.when(
              loading: () => const ThLoading(rows: 3),
              error: (e, _) => ThEmptyState(icon: Icons.cloud_off_rounded, title: 'Could not load links', message: apiErrorMessage(e)),
              data: (items) {
                if (items.isEmpty) {
                  return const ThEmptyState(
                    icon: Icons.movie_outlined,
                    title: 'Nothing shared yet',
                    message: 'Paste a reel, a post, or any link. You can also share into TravelHues from another app.',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return TripCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.type.toUpperCase(), style: const TextStyle(color: ThColors.muted, fontSize: 11, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(item.ogTitle.isEmpty ? item.url : item.ogTitle, style: const TextStyle(fontWeight: FontWeight.w700)),
                          if (item.note.isNotEmpty) Text(item.note, style: const TextStyle(color: ThColors.muted)),
                          if (item.dayRef != null)
                            Text('On day ${item.dayRef! + 1}', style: const TextStyle(color: ThColors.muted, fontSize: 12)),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              TextButton(onPressed: () => launchUrl(Uri.parse(item.url), mode: LaunchMode.externalApplication), child: const Text('Open')),
                              TextButton(onPressed: () => _place(item), child: const Text('Add to a day')),
                              TextButton(onPressed: () => _find(item), child: const Text('Make a find')),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Day buttons for "Add to a day". Uses the trip length, with no week cap.
/// A trip that has not stored a length yet still offers two weeks.
int inboxDayCount(int tripDays) => tripDays < 1 ? 14 : tripDays;
