import 'attachment_picker.dart';
import 'share_intent_stub.dart' if (dart.library.io) 'share_intent_io.dart' as intent;

/// What another app handed over: some text, or one ticket.
class SharedIn {
  const SharedIn({this.text = '', this.file, this.problem = ''});
  final String text;
  final PendingAttachment? file;

  /// Why it could not be used, in words for the traveler.
  final String problem;

  /// A link alone is a post or a reel, not a booking confirmation.
  bool get isLink => file == null && RegExp(r'^\S*https?://\S+$').hasMatch(text.trim());
}

/// Things shared from other apps, or an empty stream on web.
Stream<SharedIn> sharedIn() => intent.sharedIn();
