import 'package:receive_sharing_intent/receive_sharing_intent.dart';

/// Text and links shared into the app from the system share sheet.
Stream<String> sharedText() async* {
  try {
    final initial = await ReceiveSharingIntent.instance.getInitialMedia();
    final first = _text(initial);
    if (first.isNotEmpty) yield first;
    ReceiveSharingIntent.instance.reset();
  } catch (_) {
    // The share plugin is absent in tests and on web.
  }
  yield* ReceiveSharingIntent.instance.getMediaStream().map(_text).where((value) => value.isNotEmpty);
}

String _text(List<SharedMediaFile> files) {
  for (final file in files) {
    final value = file.path.trim();
    if (value.isNotEmpty) return value;
  }
  return '';
}
