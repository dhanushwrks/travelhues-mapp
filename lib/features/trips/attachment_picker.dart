import 'dart:convert';

import 'package:file_picker/file_picker.dart';

/// The API refuses files over 8 MB.
const maxAttachmentBytes = 8000000;

const _mimeByExtension = {
  'pdf': 'application/pdf',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
  'heic': 'image/heic',
  'heif': 'image/heif',
};

/// A file chosen on the phone, ready to upload as a `data:` URL.
class PendingAttachment {
  const PendingAttachment({required this.fileName, required this.mimeType, required this.bytes, required this.dataUrl});

  final String fileName;
  final String mimeType;
  final int bytes;
  final String dataUrl;

  bool get isPdf => mimeType == 'application/pdf';
}

class PickedAttachments {
  const PickedAttachments(this.files, this.skipped);

  final List<PendingAttachment> files;

  /// Files left out for being too large or an unsupported type.
  final int skipped;
}

/// Opens the system file picker for tickets, vouchers, and confirmations.
Future<PickedAttachments> pickAttachments() async {
  final picked = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: _mimeByExtension.keys.toList(),
  );
  final files = <PendingAttachment>[];
  var skipped = 0;
  for (final file in picked) {
    final mime = _mimeByExtension[(file.extension ?? '').toLowerCase()];
    final size = await file.length() ?? 0;
    if (mime == null || size == 0 || size > maxAttachmentBytes) {
      skipped++;
      continue;
    }
    final bytes = await file.readAsBytes();
    files.add(PendingAttachment(
      fileName: file.name,
      mimeType: mime,
      bytes: bytes.length,
      dataUrl: 'data:$mime;base64,${base64Encode(bytes)}',
    ));
  }
  return PickedAttachments(files, skipped);
}
