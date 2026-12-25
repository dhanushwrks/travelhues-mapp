import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../shared/hue/hue_kit.dart';
import '../trips/attachment_picker.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'trip_save.dart';

Future<void> openExternal(BuildContext context, String url) async {
  final ok = await launchUrl(
    Uri.parse(url),
    mode: LaunchMode.externalApplication,
  );
  if (!ok && context.mounted) hueToast(context, 'Could not open that link');
}

/// The files and links kept with a booking or a line of the before-you-go
/// list: open, add or remove them. The same everywhere.
class Attachments extends ConsumerStatefulWidget {
  const Attachments({
    super.key,
    required this.planId,
    required this.at,
    required this.title,
    required this.files,
    required this.links,
  });
  final String planId;

  /// `items/<id>` or `checks/<key>`.
  final String at;
  final String title;
  final List<PlanFile> files;
  final List<SavedLink> links;

  @override
  ConsumerState<Attachments> createState() => _AttachmentsState();
}

class _AttachmentsState extends ConsumerState<Attachments> {
  String _busy = '';

  /// Under the buttons: a toast would sit behind the sheet.
  String _error = '';

  PlanController get _plan => ref.read(planProvider(widget.planId).notifier);

  Future<void> _run(
    String what,
    Future<void> Function() call,
    String done,
  ) async {
    setState(() {
      _busy = what;
      _error = '';
    });
    try {
      await call();
      if (mounted) hueToast(context, done);
    } catch (e) {
      _error = hueError(e);
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _attach() async {
    final picked = await pickAttachments();
    if (!mounted) return;
    if (picked.skipped > 0) {
      setState(
        () => _error =
            '${picked.skipped} left out: PDFs and pictures under 8 MB only',
      );
    }
    for (final f in picked.files) {
      await _run(
        'file',
        () => _plan.addFile(widget.at, f.fileName, f.dataUrl),
        'Saved ${f.fileName}',
      );
      if (!mounted) return;
    }
  }

  Future<void> _link() async {
    final link = await showAddLink(context);
    if (link == null || !mounted) return;
    await _run(
      'link',
      () => _plan.addLink(widget.at, link.url, link.label),
      'Link saved',
    );
  }

  Future<void> _open(PlanFile file) async {
    final saved = await ref
        .read(savedTripsProvider.notifier)
        .ticket(widget.planId, file.id);
    if (!mounted) return;
    if (saved != null) return TicketScreen.open(context, file, saved);
    try {
      final url = await ref
          .read(plannerRepositoryProvider)
          .fileLink(widget.planId, file.id);
      if (!mounted) return;
      await openExternal(context, mediaUrl(url));
    } catch (e) {
      if (mounted) setState(() => _error = hueError(e));
    }
  }

  Future<void> _remove({
    required String what,
    required String name,
    required Future<void> Function() call,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove this $what?'),
        content: Text('$name is deleted from your trip.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _run('remove', call, 'Removed');
  }

  Widget _row({
    required IconData icon,
    required String title,
    required String sub,
    required VoidCallback onOpen,
    required VoidCallback onRemove,
  }) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: Hue.link),
    title: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Hue.body(14, weight: FontWeight.w600),
    ),
    subtitle: Text(
      sub,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Hue.body(12, color: Hue.muted),
    ),
    onTap: onOpen,
    trailing: IconButton(
      tooltip: 'Remove $title',
      icon: Icon(Icons.delete_outline_rounded, color: Hue.muted),
      onPressed: _busy.isNotEmpty ? null : onRemove,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final empty = widget.files.isEmpty && widget.links.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.title.toUpperCase(), style: Hue.label()),
        const SizedBox(height: 6),
        for (final f in widget.files)
          _row(
            icon: f.isPdf
                ? Icons.picture_as_pdf_outlined
                : Icons.image_outlined,
            title: f.fileName,
            sub: '${(f.sizeBytes / 1024).ceil()} KB',
            onOpen: () => _open(f),
            onRemove: () => _remove(
              what: 'file',
              name: f.fileName,
              call: () => _plan.removeFile(widget.at, f.id),
            ),
          ),
        for (final l in widget.links)
          _row(
            icon: Icons.link_rounded,
            title: l.label,
            sub: l.site,
            onOpen: () => openExternal(context, l.url),
            onRemove: () => _remove(
              what: 'link',
              name: l.label,
              call: () => _plan.removeLink(widget.at, l.id),
            ),
          ),
        if (!empty) const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: HueButton(
                'PDF or photo',
                icon: Icons.upload_file_rounded,
                secondary: true,
                busy: _busy == 'file',
                onPressed: _busy.isEmpty ? _attach : null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: HueButton(
                'Add a link',
                icon: Icons.add_link_rounded,
                secondary: true,
                busy: _busy == 'link',
                onPressed: _busy.isEmpty ? _link : null,
              ),
            ),
          ],
        ),
        if (_error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error, style: Hue.body(13, color: Hue.warn)),
          ),
        const SizedBox(height: 8),
        Text(
          'People who can change this trip can open these. "Save for offline" in the menu of the trip keeps them on your phone.',
          style: Hue.body(12, color: Hue.muted, height: 1.4),
        ),
      ],
    );
  }
}

typedef NewLink = ({String url, String label});

/// What was typed as a full https link, or null when it is not one.
String? cleanLink(String typed) {
  var text = typed.trim();
  if (text.isEmpty || text.contains(RegExp(r'\s'))) return null;
  if (!text.contains('://')) text = 'https://$text';
  final uri = Uri.tryParse(text);
  if (uri == null || uri.scheme != 'https' || !uri.host.contains('.')) {
    return null;
  }
  return text;
}

Future<NewLink?> showAddLink(BuildContext context) => showHueSheet<NewLink>(
  context,
  title: 'Add a link',
  sub: 'To a ticket, a policy or a page you will need',
  builder: (_, _) => const _AddLink(),
);

class _AddLink extends StatefulWidget {
  const _AddLink();

  @override
  State<_AddLink> createState() => _AddLinkState();
}

class _AddLinkState extends State<_AddLink> {
  final _url = TextEditingController();
  final _label = TextEditingController();
  String? _wrong;

  @override
  void dispose() {
    _url.dispose();
    _label.dispose();
    super.dispose();
  }

  void _save() {
    final url = cleanLink(_url.text);
    if (url == null) {
      setState(() => _wrong = 'Paste a link that starts with https://');
      return;
    }
    Navigator.of(context).pop((url: url, label: _label.text.trim()));
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _url,
        autofocus: true,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.next,
        autocorrect: false,
        style: Hue.body(14),
        onChanged: (_) {
          if (_wrong != null) setState(() => _wrong = null);
        },
        decoration: hueField('Paste the link').copyWith(errorText: _wrong),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _label,
        maxLength: 80,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _save(),
        style: Hue.body(14),
        decoration: hueField('A name for it, if you like'),
      ),
      const SizedBox(height: 4),
      HueButton('Save the link', onPressed: _save),
    ],
  );
}

InputDecoration hueField(String hint) => InputDecoration(
  hintText: hint,
  hintStyle: Hue.body(14, color: Hue.faint),
  filled: true,
  fillColor: Hue.white,
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: Hue.line),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: Hue.line),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: Hue.ink2, width: 1.5),
  ),
);
