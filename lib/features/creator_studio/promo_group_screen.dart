import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../shared/hue/hue_kit.dart';
import '../planner/trip_photos.dart' show photoDataUrl;
import 'service_forms.dart';
import 'studio_api.dart';

/// As many as the API takes.
const maxPromoPhotos = 5;
const maxPromoProducts = 20;

/// Opens the phone's own picker. Tests put their own here.
final promoPhotoPickerProvider = Provider<Future<List<XFile>> Function(int)>(
  (_) =>
      (most) => ImagePicker().pickMultiImage(
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
        // The picker does not take a limit of one.
        limit: most < 2 ? null : most,
      ),
);

/// "amzn.to/xyz" is as good as the full address. Empty when it is no link.
String promoLink(String text) {
  final raw = text.trim();
  if (raw.isEmpty || raw.contains(RegExp(r'\s'))) return '';
  final uri = Uri.tryParse(raw.contains('://') ? raw : 'https://$raw');
  return uri != null &&
          const {'http', 'https'}.contains(uri.scheme) &&
          uri.host.contains('.') &&
          // An email address.
          uri.userInfo.isEmpty
      ? uri.toString()
      : '';
}

/// A photo of a product: on the server already, or still on this phone.
class _Photo {
  _Photo.sent(this.url) : bytes = null;
  _Photo.picked(this.bytes) : url = '';
  String url;
  final Uint8List? bytes;
}

class _Product {
  _Product([Json row = const {}])
    : id = row.s('id'),
      name = TextEditingController(text: row.s('title')),
      about = TextEditingController(text: row.s('description')),
      link = TextEditingController(text: row.s('url')),
      photos = [for (final url in row.strs('photos')) _Photo.sent(url)];
  final String id;
  final TextEditingController name;
  final TextEditingController about;
  final TextEditingController link;
  final List<_Photo> photos;

  /// Nothing in it yet.
  bool get blank =>
      name.text.trim().isEmpty &&
      about.text.trim().isEmpty &&
      link.text.trim().isEmpty &&
      photos.isEmpty;

  String get problem => name.text.trim().isEmpty
      ? 'Give the product a name'
      : promoLink(link.text).isEmpty
      ? 'Add the link to buy it'
      : '';

  String get state => [
    name.text,
    about.text,
    link.text,
    for (final p in photos) p.url.isEmpty ? '${identityHashCode(p)}' : p.url,
  ].join('\n');

  void dispose() {
    name.dispose();
    about.dispose();
    link.dispose();
  }
}

/// `/creator/promo`: a group of products with the creator's own links.
/// [group] opens one they have, [item] puts a product from before groups into
/// a new one.
class PromoGroupScreen extends ConsumerStatefulWidget {
  const PromoGroupScreen({super.key, this.group = '', this.item = ''});
  final String group;
  final String item;

  @override
  ConsumerState<PromoGroupScreen> createState() => _PromoGroupScreenState();
}

class _PromoGroupScreenState extends ConsumerState<PromoGroupScreen> {
  late final _name = TextEditingController(text: widget.group);
  final _products = <_Product>[];

  /// The one with its fields open.
  _Product? _open;
  late var _loading = widget.group.isNotEmpty || widget.item.isNotEmpty;
  Object? _error;
  var _busy = false;

  /// They tried to save: from now on, say what is missing.
  var _asked = false;
  var _sending = '';
  var _before = '';

  @override
  void initState() {
    super.initState();
    if (_loading) {
      _load();
    } else {
      _products.add(_open = _Product());
      _before = _now;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    for (final p in _products) {
      p.dispose();
    }
    super.dispose();
  }

  String get _now => [_name.text, for (final p in _products) p.state].join('|');

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final all = await ref.read(studioApiProvider).products();
      if (!mounted) return;
      setState(() {
        _products.addAll([
          for (final row in all)
            if (widget.group.isEmpty
                ? row.s('id') == widget.item
                : row.s('group') == widget.group)
              _Product(row),
        ]);
        if (_products.isEmpty) _products.add(_Product());
        if (_products.length == 1) _open = _products.first;
        _loading = false;
        _before = _now;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  void _add() => setState(() => _products.add(_open = _Product()));

  void _remove(_Product p) {
    setState(() {
      _products.remove(p);
      if (_products.isEmpty) _products.add(_Product());
      if (_open == p) _open = _products.length == 1 ? _products.first : null;
    });
    // Its fields are on screen until the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => p.dispose());
  }

  Future<void> _pick(_Product p) async {
    final left = maxPromoPhotos - p.photos.length;
    try {
      final files = await ref.read(promoPhotoPickerProvider)(left);
      final read = [for (final f in files.take(left)) await f.readAsBytes()];
      if (!mounted || !_products.contains(p)) return;
      final good = read.where((b) => photoDataUrl(b) != null).toList();
      setState(() => p.photos.addAll(good.map(_Photo.picked)));
      if (good.length < read.length) {
        hueToast(context, 'Only JPEG and PNG photos can be added');
      } else if (files.length > left) {
        hueToast(context, 'A product can have $maxPromoPhotos photos');
      }
    } catch (_) {
      if (mounted) hueToast(context, 'Could not open your photos');
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final filled = _products.where((p) => !p.blank).toList();
    final wrong = filled.where((p) => p.problem.isNotEmpty).firstOrNull;
    if (_name.text.trim().isEmpty || filled.isEmpty || wrong != null) {
      setState(() {
        _asked = true;
        _open = wrong ?? (filled.isEmpty ? _products.first : _open);
      });
      return hueToast(
        context,
        _name.text.trim().isEmpty
            ? 'Give the group a name'
            : wrong?.problem ?? 'Add at least one product',
      );
    }
    final api = ref.read(studioApiProvider);
    setState(() => _busy = true);
    try {
      final waiting = [
        for (final p in filled)
          for (final photo in p.photos)
            if (photo.url.isEmpty) photo,
      ];
      // One by one. Those that made it are not sent again after a mistake.
      for (final (i, photo) in waiting.indexed) {
        setState(
          () => _sending = 'Sending photo ${i + 1} of ${waiting.length}',
        );
        photo.url = await api.sendProductPhoto(photoDataUrl(photo.bytes!)!);
        if (!mounted) return;
      }
      await _put(_name.text.trim(), [
        for (final p in filled)
          {
            if (p.id.isNotEmpty) 'id': p.id,
            'title': p.name.text.trim(),
            'description': p.about.text.trim(),
            'url': promoLink(p.link.text),
            'photos': [for (final photo in p.photos) photo.url],
          },
      ]);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _sending = '';
        });
      }
    }
  }

  Future<void> _put(String name, List<Json> items) async {
    await ref.read(studioApiProvider).saveProductGroup({
      if (widget.group.isNotEmpty) 'was': widget.group,
      'name': name,
      'items': items,
    });
    if (!mounted) return;
    ref.invalidate(studioProductsProvider);
    ref.invalidate(studioSetupProvider);
    _before = _now;
    _back();
  }

  Future<void> _delete() async {
    final sure = await _askFirst(
      'Delete “${widget.group}”?',
      'Its products and photos go from your page.',
      yes: 'Delete',
      no: 'Keep it',
    );
    if (!sure || !mounted) return;
    setState(() => _busy = true);
    try {
      await _put(widget.group, const []);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        hueToast(context, hueError(e));
      }
    }
  }

  Future<bool> _askFirst(
    String title,
    String text, {
    required String yes,
    required String no,
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(yes),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(no),
            ),
          ],
        ),
      ) ??
      false;

  void _back() => context.canPop()
      ? context.pop()
      : context.go('/creator/shop?tab=Promo%20items');

  Future<void> _leave() async {
    if (_busy) return;
    if (_now == _before ||
        await _askFirst(
          'Leave without saving?',
          'Your changes will be lost.',
          yes: 'Discard',
          no: 'Keep editing',
        )) {
      if (mounted) _back();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: HuePage(
      back: true,
      onBack: _leave,
      title: widget.group.isEmpty ? 'New group' : 'Edit group',
      sub: 'Products you use, with your own affiliate links',
      actions: [
        if (widget.group.isNotEmpty && !_loading && _error == null)
          HueRoundButton(
            icon: Icons.delete_outline_rounded,
            label: 'Delete this group',
            onTap: _busy ? () {} : _delete,
          ),
      ],
      footer: _loading || _error != null
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_sending.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      _sending,
                      style: Hue.body(12, color: Hue.muted),
                    ),
                  ),
                HueButton('Save group', busy: _busy, onPressed: _save),
              ],
            ),
      children: [
        if (_loading)
          const HueLoading(height: 260)
        else if (_error case final e?)
          HueError(error: e, onRetry: _load)
        else ...[
          TextField(
            key: const ValueKey('group-name'),
            controller: _name,
            enabled: !_busy,
            maxLength: 60,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.sentences,
            style: Hue.body(16, weight: FontWeight.w600),
            decoration: hueInput('My beach bag', label: 'Group name').copyWith(
              errorText: _asked && _name.text.trim().isEmpty
                  ? 'Give the group a name'
                  : null,
            ),
          ),
          for (final (i, p) in _products.indexed)
            KeyedSubtree(
              key: ObjectKey(p),
              child: IgnorePointer(ignoring: _busy, child: _card(i, p)),
            ),
          if (_products.length < maxPromoProducts)
            HueButton(
              'Add another product',
              secondary: true,
              icon: Icons.add_rounded,
              onPressed: _busy ? null : _add,
            ),
          Text(
            'Travellers see “Affiliate link” next to every product. '
            'The shop pays you when someone buys.',
            style: Hue.body(12, color: Hue.muted, height: 1.4),
          ),
        ],
      ],
    ),
  );

  Widget _card(int i, _Product p) {
    final open = _open == p;
    final name = p.name.text.trim();
    final host = Uri.tryParse(promoLink(p.link.text))?.host
        .replaceFirst('www.', '');
    return HueCard(
      padding: const EdgeInsets.all(14),
      onTap: open ? null : () => setState(() => _open = p),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (!open) ...[
                  _Thumb(p.photos.firstOrNull, size: 48),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        open || name.isEmpty ? 'Product ${i + 1}' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Hue.body(15, weight: FontWeight.w700),
                      ),
                      if (!open)
                        Text(
                          p.blank
                              ? 'Tap to fill it in'
                              : p.problem.isNotEmpty
                              ? p.problem
                              : host ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.body(
                            12,
                            color: p.blank || p.problem.isEmpty
                                ? Hue.muted
                                : Hue.rust,
                          ),
                        ),
                    ],
                  ),
                ),
                if (_products.length > 1 || !p.blank)
                  IconButton(
                    tooltip: 'Remove ${name.isEmpty ? 'this product' : name}',
                    onPressed: () => _remove(p),
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 20,
                      color: Hue.muted,
                    ),
                  ),
              ],
            ),
            if (open) ...[
              const SizedBox(height: 10),
              _field(
                p.name,
                'Product name',
                'Reef-safe sunscreen',
                max: 120,
                keyName: 'product-name-$i',
                error: name.isEmpty && !p.blank
                    ? 'Give the product a name'
                    : null,
              ),
              const SizedBox(height: 10),
              _field(
                p.link,
                'Link',
                'Paste your affiliate link',
                keyName: 'product-link-$i',
                type: TextInputType.url,
                error: promoLink(p.link.text).isEmpty && !p.blank
                    ? 'Add the link to buy it'
                    : null,
              ),
              const SizedBox(height: 10),
              _field(
                p.about,
                'Description',
                'Why you like it, in a line or two',
                max: 300,
                lines: 3,
                keyName: 'product-about-$i',
              ),
              const SizedBox(height: 14),
              Text('PHOTOS', style: Hue.label()),
              const SizedBox(height: 8),
              SizedBox(
                height: 84,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final photo in p.photos)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Stack(
                          children: [
                            _Thumb(photo, size: 84),
                            Positioned(
                              right: 0,
                              top: 0,
                              child: IconButton(
                                tooltip: 'Remove photo',
                                visualDensity: VisualDensity.compact,
                                style: IconButton.styleFrom(
                                  backgroundColor: Colors.black54,
                                  minimumSize: const Size(28, 28),
                                  padding: EdgeInsets.zero,
                                ),
                                onPressed: () =>
                                    setState(() => p.photos.remove(photo)),
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (p.photos.length < maxPromoPhotos)
                      Semantics(
                        button: true,
                        label: 'Add photos',
                        excludeSemantics: true,
                        child: Material(
                          color: Hue.hair,
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            onTap: () => _pick(p),
                            borderRadius: BorderRadius.circular(16),
                            child: SizedBox(
                              width: 84,
                              height: 84,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.add_a_photo_outlined,
                                    color: Hue.link,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${p.photos.length} of $maxPromoPhotos',
                                    style: Hue.body(11, color: Hue.muted),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label,
    String hint, {
    required String keyName,
    int? max,
    int lines = 1,
    TextInputType? type,
    String? error,
  }) => TextField(
    key: ValueKey(keyName),
    controller: controller,
    maxLength: max,
    minLines: 1,
    maxLines: lines,
    keyboardType: type,
    autocorrect: type != TextInputType.url,
    textCapitalization: type == TextInputType.url
        ? TextCapitalization.none
        : TextCapitalization.sentences,
    onChanged: (_) => setState(() {}),
    style: Hue.body(14),
    decoration: hueInput(
      hint,
      label: label,
    ).copyWith(errorText: _asked ? error : null),
  );
}

class _Thumb extends StatelessWidget {
  const _Thumb(this.photo, {required this.size});
  final _Photo? photo;
  final double size;

  @override
  Widget build(BuildContext context) => switch (photo) {
    null => KindMark('Buy', size: size),
    _Photo(:final bytes?) => ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Image.memory(
        bytes,
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: (size * 3).round(),
      ),
    ),
    _Photo(:final url) => PromoPhoto(url, size: size),
  };
}

/// A product's photo from the server, or the shopping bag when there is none.
class PromoPhoto extends StatelessWidget {
  const PromoPhoto(this.url, {super.key, required this.size});
  final String url;
  final double size;

  @override
  Widget build(BuildContext context) => url.isEmpty
      ? KindMark('Buy', size: size)
      : ClipRRect(
          borderRadius: BorderRadius.circular(size < 60 ? 12 : 16),
          child: SizedBox.square(
            dimension: size,
            child: StockArt(url, fallback: KindMark('Buy', size: size)),
          ),
        );
}
