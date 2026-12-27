import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../shared/hue/hue_kit.dart';
import '../creator_studio/studio_api.dart';
import '../planner/attachments.dart' show openExternal;
import '../trips/attachment_picker.dart';
import 'orders_repository.dart';

/// The API takes files of up to 10 MB in a Priority DM.
const maxOrderFileBytes = 10 * 1024 * 1024;

/// Tests choose files without the phone's own picker.
final orderFilePicker = Provider<Future<PickedFiles> Function()>(
  (_) =>
      () => pickFiles(maxBytes: maxOrderFileBytes),
);

/// A creator can ask for files in a Priority DM until it is closed.
bool canAskForFiles(Json o) =>
    o.s('role') == 'creator' &&
    o.s('kind') == 'dm' &&
    const {'in_progress', 'delivered'}.contains(o.s('status'));

/// Asked, and still open.
bool filesAsked(Json o) => o.m('fileAsk')['open'] == true;

String _files(int n) => n == 1 ? '1 file' : '$n files';

/// "840 KB", "2.4 MB".
String fileSize(int bytes) => bytes < 1024 * 1024
    ? '${(bytes / 1024).ceil()} KB'
    : '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';

class _Head extends StatelessWidget {
  const _Head({required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 22, color: Hue.ink),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Hue.body(16, weight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(text, style: Hue.body(13, height: 1.4)),
          ],
        ),
      ),
    ],
  );
}

/// The creator's side: ask, and see what came.
class AskFilesCard extends StatelessWidget {
  const AskFilesCard({super.key, required this.order, required this.onAsk});
  final Json order;
  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context) {
    final ask = order.m('fileAsk');
    final asked = ask.isNotEmpty;
    final sent = ask.i('sent');
    final note = ask.s('note');
    return HueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Head(
            icon: Icons.attach_file_rounded,
            title: !asked
                ? 'Need a file to answer?'
                : sent == 0
                ? 'You asked for files'
                : 'They sent ${_files(sent)}',
            text: !asked
                ? 'Ask for a booking, a map or a picture. They can send PDFs and pictures.'
                : note.isEmpty
                ? 'They come as messages below.'
                : note,
          ),
          const SizedBox(height: 12),
          HueButton(
            asked ? 'Ask again' : 'Ask for files',
            secondary: true,
            onPressed: onAsk,
          ),
        ],
      ),
    );
  }
}

/// The traveller's side: what the creator needs, and a button to send it.
class SendFilesCard extends ConsumerStatefulWidget {
  const SendFilesCard({super.key, required this.order, required this.onSent});
  final Json order;
  final VoidCallback onSent;

  @override
  ConsumerState<SendFilesCard> createState() => _SendFilesCardState();
}

class _SendFilesCardState extends ConsumerState<SendFilesCard> {
  bool _busy = false;
  String _name = '';
  double _done = 0;
  String _error = '';

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    final left = widget.order.m('fileAsk').i('left');
    final repo = ref.read(ordersRepositoryProvider);
    try {
      final picked = await ref.read(orderFilePicker)();
      final files = picked.files.take(left).toList();
      final over = picked.files.length - files.length;
      if (mounted) {
        setState(
          () => _error = [
            if (picked.skipped > 0)
              '${_files(picked.skipped)} left out: only PDFs and pictures, up to 10 MB each.',
            if (over > 0)
              '${_files(over)} left out: you can send $left more for now.',
          ].join(' '),
        );
      }
      for (final f in files) {
        if (!mounted) return;
        setState(() {
          _name = f.name;
          _done = 0;
        });
        await repo.sendFile(
          widget.order.s('id'),
          f,
          onProgress: (v) {
            if (mounted) setState(() => _done = v);
          },
        );
        if (mounted) widget.onSent();
      }
    } catch (e) {
      if (mounted) setState(() => _error = hueError(e));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _name = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ask = widget.order.m('fileAsk');
    final name = widget.order.m('creator').s('displayName').split(' ').first;
    final them = name.isEmpty ? 'The creator' : name;
    final note = ask.s('note');
    final sent = ask.i('sent');
    final left = ask.i('left');
    return HueCard(
      color: sent == 0 ? Hue.blush : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Head(
            icon: Icons.attach_file_rounded,
            title: sent == 0
                ? '$them asked for files'
                : 'You sent ${_files(sent)}',
            text: note.isEmpty
                ? 'Send what helps $them answer your question.'
                : note,
          ),
          const SizedBox(height: 12),
          if (_name.isNotEmpty) ...[
            Text(
              'Sending $_name',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Hue.body(13, weight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                // All sent, and the server is still locking it away.
                value: _done >= 1 ? null : _done,
                minHeight: 6,
                color: Hue.ink,
                backgroundColor: Hue.line,
              ),
            ),
          ] else if (left > 0)
            HueButton(
              sent == 0 ? 'Choose files' : 'Send more',
              icon: Icons.upload_file_rounded,
              secondary: sent > 0,
              busy: _busy,
              onPressed: _busy ? null : _send,
            ),
          if (_error.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(_error, style: Hue.body(13, color: Hue.warn, height: 1.4)),
          ],
          const SizedBox(height: 10),
          Text(
            left > 0
                ? '${sent == 0 ? 'Up to $left' : '$left more'} PDFs or pictures, 10 MB each. Only $them can open them. Leave out passports and cards.'
                : 'That is all for now. $them can ask for more.',
            style: Hue.body(12, color: Hue.muted, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// A file in the thread. A tap opens it.
class OrderFileTile extends ConsumerWidget {
  const OrderFileTile({
    super.key,
    required this.orderId,
    required this.file,
    required this.color,
    this.onRemove,
  });
  final String orderId;
  final Json file;
  final Color color;

  /// Only for the one who sent it.
  final VoidCallback? onRemove;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    try {
      final url = await ref
          .read(ordersRepositoryProvider)
          .fileLink(orderId, file.s('id'));
      if (context.mounted) await openExternal(context, mediaUrl(url));
    } catch (e) {
      if (context.mounted) hueToast(context, hueError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: Semantics(
          button: true,
          label: 'Open ${file.s('name')}',
          excludeSemantics: true,
          child: InkWell(
            onTap: () => _open(context, ref),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    file.s('mimeType') == 'application/pdf'
                        ? Icons.picture_as_pdf_outlined
                        : Icons.image_outlined,
                    size: 24,
                    color: color,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          file.s('name'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.body(
                            14,
                            weight: FontWeight.w600,
                            color: color,
                          ),
                        ),
                        Text(
                          fileSize(file.i('sizeBytes')),
                          style: Hue.body(
                            12,
                            color: color.withValues(alpha: .75),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      if (onRemove != null)
        IconButton(
          tooltip: 'Remove ${file.s('name')}',
          icon: Icon(Icons.close_rounded, size: 18, color: color),
          onPressed: onRemove,
        ),
    ],
  );
}
