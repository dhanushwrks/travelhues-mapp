import 'dart:io';

import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import 'attachment_picker.dart';
import 'share_intent.dart';

/// Text, links and tickets shared into the app from the system share sheet.
Stream<SharedIn> sharedIn() async* {
  try {
    final initial = await _read(await ReceiveSharingIntent.instance.getInitialMedia());
    if (initial != null) yield initial;
    ReceiveSharingIntent.instance.reset();
  } catch (_) {
    // The share plugin is absent in tests and on web.
  }
  yield* ReceiveSharingIntent.instance
      .getMediaStream()
      .asyncMap(_read)
      .where((shared) => shared != null)
      .cast<SharedIn>();
}

Future<SharedIn?> _read(List<SharedMediaFile> all) async {
  for (final shared in all) {
    final value = shared.path.trim();
    if (value.isEmpty || isOwnLink(value)) continue;
    if (shared.type == SharedMediaType.text || shared.type == SharedMediaType.url) {
      return SharedIn(text: value);
    }
    try {
      final file = File(value);
      final name = value.split('/').last;
      final ticket = attachmentFrom(name, await file.readAsBytes());
      return ticket == null
          ? const SharedIn(problem: 'Tickets can be PDFs or pictures under 8 MB')
          : SharedIn(file: ticket);
    } catch (_) {
      return const SharedIn(problem: 'That file could not be opened');
    }
  }
  return null;
}
