import 'dart:convert';

/// Something that happened just now, as the server tells it.
class LiveEvent {
  const LiveEvent(this.type, [this.data = const {}]);

  /// `hello`, `message`, `order`, `typing` or `ping`.
  final String type;
  final Map<String, dynamic> data;
}

/// Reads server-sent events. One that cannot be read is left out.
Stream<LiveEvent> readEvents(Stream<List<int>> bytes) async* {
  var type = '';
  final data = <String>[];
  await for (final line
      in bytes
          .cast<List<int>>()
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())) {
    if (line.isEmpty) {
      if (data.isNotEmpty) {
        Object? body;
        try {
          body = jsonDecode(data.join('\n'));
        } on FormatException {
          body = null;
        }
        if (body is Map) yield LiveEvent(type, body.cast<String, dynamic>());
      }
      type = '';
      data.clear();
    } else if (line.startsWith('event:')) {
      type = line.substring(6).trim();
    } else if (line.startsWith('data:')) {
      data.add(line.substring(5).trimLeft());
    }
  }
}
