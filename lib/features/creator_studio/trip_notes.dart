import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../planner/creator_extras.dart';
import '../planner/planner_models.dart' show TripNote, noteKinds;
import 'photo_strip.dart';
import 'service_forms.dart' show hueInput;
import 'studio_api.dart';

/// The notes of a trip on the creator's own pages, and a way to write one.
class StudioNotes extends StatelessWidget {
  const StudioNotes({super.key, required this.trip});
  final Json trip;

  @override
  Widget build(BuildContext context) {
    final notes = TripNote.list(trip['notes']);
    final id = trip.s('id');
    return HueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('NOTES (OPTIONAL)', style: Hue.label()),
          const SizedBox(height: 6),
          if (notes.isEmpty)
            Text(
              'Tell travellers what you wish you had known: scams to watch for, '
              'getting around, money, or the story of your trip.',
              style: Hue.body(14, color: Hue.muted, height: 1.45),
            ),
          for (final (i, note) in notes.indexed)
            NoteRow(
              note: note,
              divider: i > 0,
              onTap: () =>
                  context.push('/creator/trips/$id/note?id=${note.id}'),
            ),
          const SizedBox(height: 10),
          HueButton(
            'Write a note',
            icon: Icons.edit_note_rounded,
            secondary: true,
            onPressed: () => context.push('/creator/trips/$id/note'),
          ),
        ],
      ),
    );
  }
}

/// `/creator/trips/:id/note`: write a note, or change one.
class NoteFormScreen extends ConsumerStatefulWidget {
  const NoteFormScreen({super.key, required this.tripId, this.noteId = ''});
  final String tripId;
  final String noteId;

  @override
  ConsumerState<NoteFormScreen> createState() => _NoteFormScreenState();
}

class _NoteFormScreenState extends ConsumerState<NoteFormScreen> {
  final _title = TextEditingController();
  final _text = TextEditingController();
  String _kind = noteKinds.first;
  List<String> _photos = const [];
  bool _filled = false;
  bool _busy = false;
  String _before = '';

  String get _now => [_kind, _title.text, _text.text, ..._photos].join('\n');

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  void _fill(Json trip) {
    if (_filled) return;
    _filled = true;
    final note = TripNote.list(trip['notes'])
        .where((n) => n.id == widget.noteId)
        .firstOrNull;
    if (note != null) {
      _title.text = note.title;
      _text.text = note.text;
      _kind = note.kind;
      _photos = note.photos;
    }
    _before = _now;
  }

  Future<void> _send(
    Future<Json> Function(StudioApi api) call,
    String done,
  ) async {
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await call(ref.read(studioApiProvider));
      ref.invalidate(studioTripProvider(widget.tripId));
      if (!mounted) return;
      _before = _now;
      hueToast(context, done);
      _back();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      hueToast(context, hueError(e));
    }
  }

  void _save(bool live) {
    if (_title.text.trim().isEmpty) {
      return hueToast(context, 'Give the note a title');
    }
    if (_text.text.trim().isEmpty) {
      return hueToast(context, 'Write something first');
    }
    _send(
      (api) => api.saveNote(widget.tripId, {
        if (widget.noteId.isNotEmpty) 'id': widget.noteId,
        'kind': _kind,
        'title': _title.text.trim(),
        'text': _text.text.trim(),
        'photos': _photos,
      }),
      live ? 'Travellers can read it now' : 'Saved with the trip',
    );
  }

  Future<bool> _sure(String title, String text, String yes, String no) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(yes),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(no),
            ),
          ],
        ),
      ) ??
      false;

  void _back() => context.canPop()
      ? context.pop()
      : context.go('/creator/trips/${widget.tripId}');

  Future<void> _leave() async {
    if (_busy) return;
    if (_now == _before ||
        await _sure(
          'Leave without saving?',
          'What you wrote will be lost.',
          'Discard',
          'Keep writing',
        )) {
      if (mounted) _back();
    }
  }

  Future<void> _delete() async {
    if (await _sure(
          'Delete this note?',
          'It goes from your trip for everyone.',
          'Delete',
          'Keep it',
        ) &&
        mounted) {
      await _send(
        (api) => api.removeNote(widget.tripId, widget.noteId),
        'Deleted',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(studioTripProvider(widget.tripId));
    final t = trip.asData?.value;
    if (t == null) {
      return HuePage(
        back: true,
        title: 'Note',
        children: [
          if (trip.hasError)
            HueError(
              error: trip.error!,
              onRetry: () => ref.invalidate(studioTripProvider(widget.tripId)),
            )
          else
            const HueLoading(height: 260),
        ],
      );
    }
    _fill(t);
    final live = t.s('status') == 'live';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _leave();
      },
      child: HuePage(
        back: true,
        onBack: _leave,
        title: widget.noteId.isEmpty ? 'Write a note' : 'Change the note',
        sub: t.s('title'),
        footer: HueButton(
          'Save the note',
          busy: _busy,
          onPressed: () => _save(live),
        ),
        children: [
          HueChipWrap(
            options: noteKinds,
            isSelected: (k) => k == _kind,
            onTap: (k) => setState(() => _kind = k),
          ),
          if (_kind == 'Scam alert')
            HueCard(
              color: Hue.blush,
              child: Text(
                'Say what happens, where, and how to get out of it. Leave out the names of people and shops.',
                style: Hue.body(13, color: Hue.rust, height: 1.45),
              ),
            ),
          TextField(
            key: const ValueKey('note-title'),
            controller: _title,
            maxLength: 120,
            textCapitalization: TextCapitalization.sentences,
            style: Hue.body(16, weight: FontWeight.w600),
            decoration: hueInput(switch (_kind) {
              'Scam alert' => 'The temple that is “closed today”',
              'Getting around' => 'Take the boat, not the taxi',
              'Money' => 'Which cash machines charge least',
              'Story' => 'Why we stayed a week longer',
              _ => 'What I wish I had packed',
            }, label: 'Title'),
          ),
          TextField(
            key: const ValueKey('note-text'),
            controller: _text,
            minLines: 10,
            maxLines: null,
            maxLength: 10000,
            textCapitalization: TextCapitalization.sentences,
            style: Hue.body(15, height: 1.55),
            decoration: hueInput('Write it as you would tell a friend.')
                .copyWith(alignLabelWithHint: true),
          ),
          Text('PHOTOS', style: Hue.label()),
          PhotoStrip(
            photos: _photos,
            onChanged: (photos) async => setState(() => _photos = photos),
          ),
          Text(
            live
                ? 'Everyone can read your notes, also before they unlock the trip. It shows as soon as you save it.'
                : 'Everyone can read your notes, also before they unlock the trip. This one shows once the trip is published.',
            style: Hue.body(13, color: Hue.muted, height: 1.45),
          ),
          if (widget.noteId.isNotEmpty)
            TextButton.icon(
              onPressed: _busy ? null : _delete,
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: Hue.warn,
              ),
              label: Text(
                'Delete the note',
                style: Hue.body(13, weight: FontWeight.w600, color: Hue.warn),
              ),
            ),
        ],
      ),
    );
  }
}
