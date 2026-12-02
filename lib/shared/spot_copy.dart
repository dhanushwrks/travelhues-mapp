/// The API stores a find's tips and links inside its description text. These
/// helpers match the web app's `packDescription` / `unpackDescription` so both
/// clients read and write the same format.
String packSpotDescription({
  required String summary,
  String tips = '',
  String booking = '',
  String reference = '',
}) {
  var text = summary.trim();
  if (tips.trim().isNotEmpty) text += '\n\nTips\n${tips.trim()}';
  if (booking.trim().isNotEmpty) text += '\n\nBooking: ${booking.trim()}';
  if (reference.trim().isNotEmpty) text += '\n\nReference: ${reference.trim()}';
  return text;
}

class SpotCopy {
  const SpotCopy({
    required this.summary,
    this.tips = '',
    this.booking = '',
    this.reference = '',
  });

  final String summary;
  final String tips;
  final String booking;
  final String reference;
}

SpotCopy unpackSpotDescription(String description) {
  var text = description;
  var reference = '';
  var booking = '';
  final ref = RegExp(r'\n\nReference: (https://\S+)\s*$').firstMatch(text);
  if (ref != null) {
    reference = ref.group(1)!;
    text = text.substring(0, ref.start);
  }
  final book = RegExp(r'\n\nBooking: (https://\S+)\s*$').firstMatch(text);
  if (book != null) {
    booking = book.group(1)!;
    text = text.substring(0, book.start);
  }
  var tips = '';
  const marker = '\n\nTips\n';
  final index = text.lastIndexOf(marker);
  if (index >= 0) {
    tips = text.substring(index + marker.length).trim();
    text = text.substring(0, index);
  }
  return SpotCopy(
    summary: text.trim(),
    tips: tips,
    booking: booking,
    reference: reference,
  );
}
