import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:image_picker/image_picker.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../shared/widgets/motion.dart';

/// The API refuses pictures over 2 MB.
const maxPhotoBytes = 2000000;

class PickedPhotos {
  const PickedPhotos(this.images, this.skipped);

  final List<String> images;
  final int skipped;
}

/// Opens the gallery and returns the pictures as `data:` URLs.
Future<PickedPhotos> pickPhotos({int limit = 8}) async {
  final files = await ImagePicker().pickMultiImage(
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 82,
    limit: limit < 2 ? null : limit,
  );
  final images = <String>[];
  var skipped = 0;
  for (final file in files.take(limit)) {
    final bytes = await file.readAsBytes();
    if (bytes.length > maxPhotoBytes) {
      skipped++;
      continue;
    }
    final name = file.name.toLowerCase();
    final mime = file.mimeType ??
        (name.endsWith('.png')
            ? 'image/png'
            : name.endsWith('.webp')
                ? 'image/webp'
                : 'image/jpeg');
    images.add('data:$mime;base64,${base64Encode(bytes)}');
  }
  return PickedPhotos(images, skipped);
}

ImageProvider? photoProvider(String value) {
  if (value.isEmpty) return null;
  if (value.startsWith('data:')) {
    return MemoryImage(base64Decode(value.substring(value.indexOf(',') + 1)));
  }
  return CachedNetworkImageProvider(mediaUrl(value));
}

void showNote(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Section label used to break long forms into calm groups.
class FormSection extends StatelessWidget {
  const FormSection(this.title, {super.key, this.hint});

  final String title;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          if (hint != null) ...[
            const SizedBox(height: 2),
            Text(hint!, style: const TextStyle(color: ThColors.muted, fontSize: 13, height: 1.4)),
          ],
        ],
      ),
    );
  }
}

/// A labelled dropdown that matches the text fields.
class ChoiceField<T> extends StatelessWidget {
  const ChoiceField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.labelOf,
    this.emptyLabel = 'Not needed',
  });

  final String label;
  final T? value;
  final List<T> options;
  final ValueChanged<T?> onChanged;
  final String Function(T)? labelOf;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T?>(
      initialValue: options.contains(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      borderRadius: BorderRadius.circular(16),
      items: [
        DropdownMenuItem<T?>(value: null, child: Text(emptyLabel, style: const TextStyle(color: ThColors.muted))),
        for (final option in options)
          DropdownMenuItem<T?>(
            value: option,
            child: Text(labelOf?.call(option) ?? '$option', overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

/// "Purchase only" switch with the price in rupees.
class PurchaseAccessFields extends StatelessWidget {
  const PurchaseAccessFields({
    super.key,
    required this.purchaseOnly,
    required this.price,
    required this.onPurchaseOnlyChanged,
  });

  final bool purchaseOnly;
  final TextEditingController price;
  final ValueChanged<bool> onPurchaseOnlyChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
      decoration: BoxDecoration(
        color: ThColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ThColors.border),
      ),
      child: Column(
        children: [
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: purchaseOnly,
            onChanged: (value) {
              HapticFeedback.selectionClick();
              onPurchaseOnlyChanged(value);
            },
            title: const Text('Purchase only', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: const Text(
              'Travelers see a lock and unlock it before opening the full content.',
              style: TextStyle(fontSize: 12.5, height: 1.4),
            ),
          ),
          AnimatedSize(
            duration: ThMotion.medium,
            curve: ThMotion.outExpo,
            alignment: Alignment.topCenter,
            child: purchaseOnly
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TextField(
                      controller: price,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(labelText: 'Price', prefixText: '₹ '),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// Horizontal strip of pictures. Existing pictures are URLs; new ones are
/// `data:` URLs that upload when the form is saved. The first is the cover.
class PhotoTray extends StatelessWidget {
  const PhotoTray({
    super.key,
    required this.images,
    required this.onChanged,
    this.limit = 8,
    this.label = 'Pictures',
  });

  final List<String> images;
  final ValueChanged<List<String>> onChanged;
  final int limit;
  final String label;

  Future<void> _add(BuildContext context) async {
    final room = limit - images.length;
    if (room <= 0) {
      showNote(context, 'Up to $limit pictures');
      return;
    }
    final picked = await pickPhotos(limit: room);
    if (!context.mounted) return;
    if (picked.images.isNotEmpty) onChanged([...images, ...picked.images]);
    if (picked.skipped > 0) {
      showNote(
        context,
        picked.skipped == 1
            ? 'One picture was over 2 MB and was skipped'
            : '${picked.skipped} pictures were over 2 MB and were skipped',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
            Text('${images.length}/$limit', style: const TextStyle(color: ThColors.muted, fontSize: 12)),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 104,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              Pressable(
                onTap: () => _add(context),
                child: Container(
                  width: 104,
                  decoration: BoxDecoration(
                    color: ThColors.card,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: ThColors.border),
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_photo_alternate_outlined, color: ThColors.primary),
                      SizedBox(height: 4),
                      Text('Add', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
              for (var i = 0; i < images.length; i++)
                Padding(
                  key: ValueKey('${images[i].hashCode}-$i'),
                  padding: const EdgeInsets.only(left: 10),
                  child: _Thumb(
                    image: images[i],
                    cover: i == 0,
                    onRemove: () => onChanged([...images]..removeAt(i)),
                    onMakeCover: i == 0
                        ? null
                        : () {
                            final next = [...images];
                            final item = next.removeAt(i);
                            onChanged([item, ...next]);
                          },
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.image, required this.cover, required this.onRemove, this.onMakeCover});

  final String image;
  final bool cover;
  final VoidCallback onRemove;
  final VoidCallback? onMakeCover;

  @override
  Widget build(BuildContext context) {
    return FadeSlideIn(
      duration: ThMotion.medium,
      offset: const Offset(0.1, 0),
      child: Container(
        width: 104,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          image: DecorationImage(image: photoProvider(image)!, fit: BoxFit.cover),
        ),
        child: Stack(
          children: [
            Positioned(
              top: 6,
              right: 6,
              child: _RoundIcon(icon: Icons.close_rounded, onTap: onRemove, tooltip: 'Remove'),
            ),
            if (cover)
              Positioned(
                left: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: const Text('Cover', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                ),
              )
            else if (onMakeCover != null)
              Positioned(
                left: 6,
                bottom: 6,
                child: _RoundIcon(icon: Icons.star_outline_rounded, onTap: onMakeCover!, tooltip: 'Make cover'),
              ),
          ],
        ),
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({required this.icon, required this.onTap, required this.tooltip});

  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), shape: BoxShape.circle),
          child: Icon(icon, size: 16, color: Colors.white),
        ),
      ),
    );
  }
}

/// Sticky bottom bar with a save button, used by every studio form.
class SaveBar extends StatelessWidget {
  const SaveBar({
    super.key,
    required this.label,
    required this.pendingLabel,
    required this.pending,
    required this.onPressed,
    this.error = '',
  });

  final String label;
  final String pendingLabel;
  final bool pending;
  final VoidCallback onPressed;
  final String error;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(20, 10, 20, 12 + MediaQuery.paddingOf(context).bottom * 0.5),
      decoration: BoxDecoration(
        color: ThColors.background,
        boxShadow: [
          BoxShadow(
            color: ThColors.foreground.withValues(alpha: 0.07),
            blurRadius: 20,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedMessage(message: error),
          if (error.isNotEmpty) const SizedBox(height: 8),
          PendingButton(label: label, pendingLabel: pendingLabel, pending: pending, onPressed: onPressed),
        ],
      ),
    );
  }
}

/// Confirms archiving or restoring, then runs [action].
Future<bool> confirmArchive(
  BuildContext context, {
  required String noun,
  required bool archived,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(archived ? 'Restore this $noun?' : 'Archive this $noun?'),
      content: Text(
        archived
            ? 'It will be visible to travelers again.'
            : 'Travelers will no longer see it. You can restore it any time.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.of(dialog).pop(true),
          child: Text(archived ? 'Restore' : 'Archive'),
        ),
      ],
    ),
  );
  return ok == true;
}

int? parsePositive(String text) {
  final digits = text.replaceAll(RegExp(r'[^\d]'), '');
  return digits.isEmpty ? null : int.tryParse(digits);
}

bool validLink(String value) {
  final trimmed = value.trim();
  return trimmed.isEmpty || RegExp(r'^https://\S+$', caseSensitive: false).hasMatch(trimmed);
}

/// Tappable row showing the dropped pin (or inviting one).
class PinTile extends StatelessWidget {
  const PinTile({super.key, required this.pin, required this.onTap});

  final LatLng? pin;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final set = pin != null;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: ThColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: set ? ThColors.primary.withValues(alpha: 0.5) : ThColors.border),
        ),
        child: Row(
          children: [
            Icon(set ? Icons.location_on_rounded : Icons.add_location_alt_outlined,
                color: set ? ThColors.primary : ThColors.muted),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                set
                    ? '${pin!.latitude.toStringAsFixed(4)}, ${pin!.longitude.toStringAsFixed(4)}'
                    : 'Drop a pin on the map',
                style: TextStyle(fontWeight: FontWeight.w600, color: set ? ThColors.foreground : ThColors.muted),
              ),
            ),
            Text(set ? 'Change' : 'Open map',
                style: const TextStyle(color: ThColors.primary, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
