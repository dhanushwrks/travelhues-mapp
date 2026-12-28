import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'planner_repository.dart';

/// What a creator put on their trip, as travellers see it: pictures, booking
/// links, names of days and notes.

/// The creator's own link. Not one of ours, so it says who earns.
class CreatorLinkButton extends StatelessWidget {
  const CreatorLinkButton(this.link, {super.key});
  final CreatorLink link;

  Future<void> _open(BuildContext context) async {
    var ok = false;
    try {
      ok = await launchUrl(
        Uri.parse(mediaUrl(link.open)),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // Said below.
    }
    if (!ok && context.mounted) hueToast(context, 'Could not open that link');
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      HueButton(
        'Book on ${link.store}',
        icon: Icons.open_in_new_rounded,
        onPressed: () => _open(context),
      ),
      const SizedBox(height: 6),
      Text(
        'Affiliate link: ${link.by.isEmpty ? 'the creator' : link.by} may earn when you book.',
        textAlign: TextAlign.center,
        style: Hue.body(12, color: Hue.muted, height: 1.4),
      ),
    ],
  );
}

/// The creator's pictures, one at a time, with who took them.
class CreatorPhotos extends StatefulWidget {
  const CreatorPhotos(this.photos, {super.key, this.by = ''});
  final List<String> photos;
  final String by;

  @override
  State<CreatorPhotos> createState() => _CreatorPhotosState();
}

class _CreatorPhotosState extends State<CreatorPhotos> {
  int _at = 0;

  @override
  Widget build(BuildContext context) {
    final n = widget.photos.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: 210,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PageView.builder(
                    itemCount: n,
                    onPageChanged: (i) => setState(() => _at = i),
                    itemBuilder: (_, i) => Semantics(
                      image: true,
                      label: 'Photo ${i + 1} of $n',
                      child: StockArt(widget.photos[i]),
                    ),
                  ),
                  if (n > 1)
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: IgnorePointer(
                        child: HueBadge(
                          '${_at + 1} of $n',
                          bg: const Color(0xB312232A),
                          fg: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (widget.by.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${n == 1 ? 'Photo' : 'Photos'} by ${widget.by}',
                style: Hue.body(12, color: Hue.muted),
              ),
            ),
        ],
      ),
    );
  }
}

/// Up to three small ones under a line of a day.
class SmallPhotos extends StatelessWidget {
  const SmallPhotos(this.photos, {super.key});
  final List<String> photos;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 2),
    child: Row(
      children: [
        for (final url in photos.take(3))
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(width: 64, height: 48, child: StockArt(url)),
            ),
          ),
        if (photos.length > 3)
          Text(
            '+${photos.length - 3}',
            style: Hue.body(12, weight: FontWeight.w700, color: Hue.muted),
          ),
      ],
    ),
  );
}

/// Gives a day a name of its own, or takes it off again.
Future<void> nameDay(
  BuildContext context,
  WidgetRef ref,
  String planId,
  PlanDay day,
) async {
  final title = await showHueSheet<String>(
    context,
    title: 'Name day ${day.n}',
    sub: 'Without one, a day is called after what is on it.',
    builder: (_, _) => _NameField(
      day.title,
      hint: 'Island hopping and a slow lunch',
    ),
  );
  if (title == null || title == day.title) return;
  try {
    await ref.read(planProvider(planId).notifier).nameDay(day.n, title);
  } catch (e) {
    if (context.mounted) hueToast(context, hueError(e));
  }
}

/// Gives the trip a name of their own.
Future<void> nameTrip(
  BuildContext context,
  WidgetRef ref,
  PlanSummary trip,
) async {
  final title = await showHueSheet<String>(
    context,
    title: 'Name your trip',
    sub: 'Everyone on it sees the name. Leave it empty to call it after its countries.',
    builder: (_, _) => _NameField(
      trip.title,
      hint: 'Mum turns sixty',
      off: 'Use the usual name',
    ),
  );
  if (title == null || title == trip.title) return;
  try {
    await ref.read(planProvider(trip.id).notifier).rename(title);
    ref.invalidate(myPlansProvider);
  } catch (e) {
    if (context.mounted) hueToast(context, hueError(e));
  }
}

class _NameField extends StatefulWidget {
  const _NameField(
    this.title, {
    required this.hint,
    this.off = 'Take the name off',
  });

  /// The button that goes back to the usual name.
  final String off;
  final String title;
  final String hint;

  @override
  State<_NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<_NameField> {
  late final _name = TextEditingController(text: widget.title);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_name.text.trim());

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        key: const ValueKey('day-name'),
        controller: _name,
        autofocus: true,
        maxLength: 80,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _done(),
        style: Hue.body(16, weight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: widget.hint,
          filled: true,
          fillColor: Hue.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: Hue.line),
          ),
        ),
      ),
      const SizedBox(height: 8),
      HueButton('Save', onPressed: _done),
      if (widget.title.isNotEmpty) ...[
        const SizedBox(height: 8),
        HueButton(
          widget.off,
          secondary: true,
          onPressed: () => Navigator.of(context).pop(''),
        ),
      ],
    ],
  );
}

// ───────────────────────────── Notes ─────────────────────────────

IconData noteIcon(String kind) => switch (kind) {
  'Scam alert' => Icons.gpp_maybe_outlined,
  'Getting around' => Icons.directions_transit_outlined,
  'Money' => Icons.payments_outlined,
  'Story' => Icons.auto_stories_outlined,
  _ => Icons.lightbulb_outline_rounded,
};

/// One note in a list. A scam alert stands out: it is the one not to miss.
class NoteRow extends StatelessWidget {
  const NoteRow({
    super.key,
    required this.note,
    required this.onTap,
    this.divider = false,
  });
  final TripNote note;
  final VoidCallback onTap;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final alert = note.kind == 'Scam alert';
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: divider
            ? BoxDecoration(
                border: Border(top: BorderSide(color: Hue.hair)),
              )
            : null,
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: alert ? Hue.blush : Hue.sand,
                shape: BoxShape.circle,
              ),
              child: Icon(
                noteIcon(note.kind),
                size: 21,
                color: alert ? Hue.rust : Hue.ink2,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    note.kind,
                    style: Hue.body(12, color: alert ? Hue.rust : Hue.muted),
                  ),
                  Text(
                    note.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.body(15, weight: FontWeight.w700, height: 1.3),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: Hue.muted),
          ],
        ),
      ),
    );
  }
}

/// "Notes from Nila", on their trip and on a plan made from it.
class TripNotes extends StatelessWidget {
  const TripNotes({
    super.key,
    required this.tripId,
    required this.by,
    required this.notes,
  });
  final String tripId;
  final String by;
  final List<TripNote> notes;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      HueSectionHeader(by.isEmpty ? 'Good to know' : 'Notes from $by'),
      const SizedBox(height: 10),
      HueCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        child: Column(
          children: [
            for (final (i, note) in notes.indexed)
              NoteRow(
                note: note,
                divider: i > 0,
                onTap: () => context.push('/t/$tripId/notes/${note.id}'),
              ),
          ],
        ),
      ),
    ],
  );
}

/// `/t/:id/notes/:note`: one note to read.
class TripNoteScreen extends ConsumerWidget {
  const TripNoteScreen({super.key, required this.tripId, required this.noteId});
  final String tripId;
  final String noteId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(templateProvider(tripId));
    final t = trip.asData?.value;
    final note = t?.notes.where((n) => n.id == noteId).firstOrNull;
    if (note == null) {
      return HuePage(
        back: true,
        title: 'Note',
        children: [
          if (trip.isLoading)
            const HueLoading(height: 260)
          else if (trip.hasError)
            HueError(
              error: trip.error!,
              onRetry: () => ref.invalidate(templateProvider(tripId)),
            )
          else
            HueCard(
              child: Text(
                'This note is not there any more.',
                style: Hue.body(14, color: Hue.muted),
              ),
            ),
        ],
      );
    }
    final by = t!.card.creator;
    final alert = note.kind == 'Scam alert';
    return HuePage(
      back: true,
      title: note.title,
      titleScrolls: true,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            HueBadge(
              note.kind,
              bg: alert ? Hue.blush : Hue.mint,
              fg: alert ? Hue.rust : Hue.green,
            ),
            if (by != null)
              InkWell(
                onTap: () => context.push('/u/${by.username}'),
                child: Text(
                  'By ${by.displayName}',
                  style: Hue.body(14, weight: FontWeight.w600, color: Hue.link),
                ),
              ),
          ],
        ),
        if (note.photos.isNotEmpty)
          CreatorPhotos(note.photos, by: by?.displayName ?? ''),
        SelectableText(
          note.text,
          style: Hue.body(16, color: Hue.ink2, height: 1.65),
        ),
        Text(
          'Written by the creator from their own trip. Things change, so check before you go.',
          style: Hue.body(12, color: Hue.muted, height: 1.5),
        ),
      ],
    );
  }
}
