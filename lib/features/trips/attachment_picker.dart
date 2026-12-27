import 'dart:convert';
import 'dart:typed_data';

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

/// A file ready to upload, or null when it is too large or not a ticket.
PendingAttachment? attachmentFrom(String name, Uint8List bytes) {
  final mime = _mimeByExtension[name.split('.').last.toLowerCase()];
  if (mime == null || bytes.isEmpty || bytes.length > maxAttachmentBytes) return null;
  return PendingAttachment(
    fileName: name,
    mimeType: mime,
    bytes: bytes.length,
    dataUrl: 'data:$mime;base64,${base64Encode(bytes)}',
  );
}

class PickedAttachments {
  const PickedAttachments(this.files, this.skipped);

  final List<PendingAttachment> files;

  /// Files left out for being too large or an unsupported type.
  final int skipped;
}

/// A PDF or a picture as it is on the phone.
typedef PickedFile = ({String name, String mimeType, Uint8List bytes});

/// `skipped`: files left out for being too large or an unsupported type.
typedef PickedFiles = ({List<PickedFile> files, int skipped});

/// Opens the system file picker for PDFs and pictures.
Future<PickedFiles> pickFiles({required int maxBytes}) async {
  final picked = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: _mimeByExtension.keys.toList(),
  );
  final files = <PickedFile>[];
  var skipped = 0;
  for (final file in picked) {
    final mime = _mimeByExtension[(file.extension ?? '').toLowerCase()];
    final size = await file.length() ?? 0;
    if (mime == null || size == 0 || size > maxBytes) {
      skipped++;
      continue;
    }
    files.add((name: file.name, mimeType: mime, bytes: await file.readAsBytes()));
  }
  return (files: files, skipped: skipped);
}

/// The same for tickets, vouchers and confirmations, ready to upload.
Future<PickedAttachments> pickAttachments() async {
  final picked = await pickFiles(maxBytes: maxAttachmentBytes);
  final files = <PendingAttachment>[];
  var skipped = picked.skipped;
  for (final file in picked.files) {
    final ready = attachmentFrom(file.name, file.bytes);
    ready == null ? skipped++ : files.add(ready);
  }
  return PickedAttachments(files, skipped);
}
