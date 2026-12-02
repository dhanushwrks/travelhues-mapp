import 'share_intent_stub.dart' if (dart.library.io) 'share_intent_io.dart' as intent;

/// Shared text from another app, or an empty stream on web.
Stream<String> sharedText() => intent.sharedText();
