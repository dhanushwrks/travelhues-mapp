import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../shared/models/story.dart';
import '../../shared/spot_copy.dart';
import '../../shared/widgets/motion.dart';
import '../onboarding/onboarding_kit.dart';
import 'pin_picker.dart';
import 'studio_kit.dart';
import 'studio_providers.dart';
import 'studio_repository.dart';

const _difficulties = ['Easy', 'Moderate', 'Hard'];
const _seasons = ['Year round', 'Dry months', 'Cool months', 'Monsoon'];
const _ages = ['All ages', 'Families', 'Adults'];

final spotCatalogProvider = FutureProvider.autoDispose<List<SpotCatalogItem>>((ref) {
  return ref.watch(studioRepositoryProvider).loadCatalog();
});

/// Adds or edits a find (one stop in a story).
class SpotFormScreen extends ConsumerStatefulWidget {
  const SpotFormScreen({super.key, required this.storySlug, this.spotId, this.trip = false});

  final String storySlug;
  final String? spotId;
  final bool trip;

  @override
  ConsumerState<SpotFormScreen> createState() => _SpotFormScreenState();
}

class _SpotFormScreenState extends ConsumerState<SpotFormScreen> {
  final _title = TextEditingController();
  final _summary = TextEditingController();
  final _tips = TextEditingController();
  final _place = TextEditingController();
  final _minutes = TextEditingController();
  final _cost = TextEditingController();
  final _booking = TextEditingController();
  final _reference = TextEditingController();
  final _price = TextEditingController(text: '99');
  String? _category;
  String? _kind;
  String? _difficulty;
  String? _season;
  String? _age;
  LatLng? _pin;
  List<String> _images = [];
  var _purchaseOnly = false;
  var _filled = false;
  var _pending = false;
  var _error = '';

  bool get _editing => widget.spotId != null;

  @override
  void dispose() {
    for (final c in [_title, _summary, _tips, _place, _minutes, _cost, _booking, _reference, _price]) {
      c.dispose();
    }
    super.dispose();
  }

  void _prefill(Story story, List<SpotCatalogItem> catalog) {
    final spot = story.spots.where((s) => s.id == widget.spotId).firstOrNull;
    if (spot == null) return;
    final copy = unpackSpotDescription(spot.description);
    _title.text = spot.title;
    _summary.text = copy.summary;
    _tips.text = copy.tips;
    _booking.text = copy.booking;
    _reference.text = copy.reference;
    _place.text = spot.address;
    _minutes.text = spot.avgMinutes > 0 ? '${spot.avgMinutes}' : '';
    _cost.text = spot.avgCostThb > 0 ? '${spot.avgCostThb}' : '';
    _category = spot.type;
    final kinds = catalog.where((c) => c.slug == spot.type).firstOrNull?.kinds ?? const [];
    for (final tag in spot.tags) {
      if (kinds.contains(tag)) {
        _kind = tag;
      } else if (_difficulties.contains(tag)) {
        _difficulty = tag;
      } else if (_seasons.contains(tag)) {
        _season = tag;
      } else if (_ages.contains(tag)) {
        _age = tag;
      }
    }
    if (spot.lat.abs() > 0.0001 || spot.lng.abs() > 0.0001) _pin = LatLng(spot.lat, spot.lng);
    _images = [...spot.images];
    _purchaseOnly = spot.purchaseOnly;
    _price.text = '${spot.priceInr}';
  }

  Future<void> _pickPin(Story story) async {
    final point = await PinPickerScreen.open(
      context,
      start: LatLng(story.destination.lat, story.destination.lng),
      current: _pin,
      title: 'Where is it?',
      zoomedIn: true,
    );
    if (point != null && mounted) setState(() => _pin = point);
  }

  Future<void> _save(Story story) async {
    String? problem;
    if (_title.text.trim().isEmpty) {
      problem = 'Add a name';
    } else if (_summary.text.trim().length < 20) {
      problem = 'About needs at least a sentence';
    } else if (_category == null) {
      problem = 'Choose a category';
    } else if (_place.text.trim().isEmpty) {
      problem = 'Name the place';
    } else if (_pin == null) {
      problem = 'Drop a pin on the map';
    } else if (_images.isEmpty) {
      problem = 'Add at least one picture';
    } else if (!validLink(_booking.text) || !validLink(_reference.text)) {
      problem = 'Links need to start with https://';
    }
    if (problem != null) {
      HapticFeedback.mediumImpact();
      setState(() => _error = problem!);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _pending = true;
      _error = '';
    });
    final repo = ref.read(studioRepositoryProvider);
    try {
      final images = await repo.uploadAll(_images);
      final body = <String, dynamic>{
        'type': _category,
        'title': _title.text.trim(),
        'description': packSpotDescription(
          summary: _summary.text,
          tips: _tips.text,
          booking: _booking.text,
          reference: _reference.text,
        ),
        'images': images,
        'lat': _pin!.latitude,
        'lng': _pin!.longitude,
        'address': _place.text.trim(),
        'avgMinutes': parsePositive(_minutes.text) ?? 0,
        'avgCostThb': parsePositive(_cost.text) ?? 0,
        'tags': [
          if (_kind != null) _kind,
          if (_difficulty != null) _difficulty,
          if (_season != null) _season,
          if (_age != null) _age,
        ],
        'purchaseOnly': _purchaseOnly,
        'priceInr': _purchaseOnly ? (parsePositive(_price.text) ?? 99).clamp(1, 1000000) : 99,
      };
      if (_editing) {
        await repo.updateSpot(story.slug, widget.spotId!, body);
      } else {
        await repo.createSpot(story.slug, {'id': StudioRepository.slugify(_title.text, 'spot'), ...body});
      }
      refreshStudio(ref);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not save the find'));
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(myStoryProvider(widget.storySlug));
    final catalog = ref.watch(spotCatalogProvider).value ?? seedSpotCatalog;
    final title = _editing ? 'Edit find' : 'New find';

    final story = async.value;
    if (story == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: async.isLoading
            ? const ThLoading(rows: 3)
            : const ThEmptyState(
                icon: Icons.search_off_rounded,
                title: 'Story not found',
                message: 'That story is not on your desk.',
              ),
      );
    }
    if (_editing && !_filled) {
      _filled = true;
      _prefill(story, catalog);
      if (story.spots.every((s) => s.id != widget.spotId)) {
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: const ThEmptyState(
            icon: Icons.search_off_rounded,
            title: 'Find not found',
            message: 'That find is not in this story.',
          ),
        );
      }
    }
    final chosen = catalog.where((c) => c.slug == _category).firstOrNull;

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                if (!_editing)
                  const FadeSlideIn(
                    child: Text(
                      'A find is one stop in this story: a room, a meal, a walk, a shop. Plans line finds up by day.',
                      style: TextStyle(color: ThColors.muted, height: 1.5),
                    ),
                  ),
                const SizedBox(height: 16),
                StepField(
                  controller: _title,
                  label: 'Name',
                  hint: 'The place, in a few words',
                  autofocus: false,
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 12),
                StepField(
                  controller: _summary,
                  label: 'About it',
                  hint: 'What you would tell a friend before they go',
                  autofocus: false,
                  maxLines: 6,
                  minLines: 3,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 12),
                StepField(
                  controller: _tips,
                  label: 'Tips (optional)',
                  hint: 'Go before noon. Cash is easier than a card.',
                  autofocus: false,
                  maxLines: 4,
                  minLines: 2,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const FormSection('Category'),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceField<String>(
                        label: 'Category',
                        value: _category,
                        options: [for (final c in catalog) c.slug],
                        labelOf: (slug) => catalog.firstWhere((c) => c.slug == slug).label,
                        emptyLabel: 'Choose one',
                        onChanged: (v) => setState(() {
                          _category = v;
                          _kind = null;
                        }),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ChoiceField<String>(
                        label: 'Kind',
                        value: _kind,
                        options: chosen?.kinds ?? const [],
                        emptyLabel: chosen == null ? 'Pick a category' : 'Choose one',
                        onChanged: (v) => setState(() => _kind = v),
                      ),
                    ),
                  ],
                ),
                const FormSection('Where is it', hint: 'Drop a pin, then name the place.'),
                PinTile(pin: _pin, onTap: () => _pickPin(story)),
                const SizedBox(height: 12),
                StepField(
                  controller: _place,
                  label: 'Place name',
                  autofocus: false,
                  textCapitalization: TextCapitalization.words,
                ),
                const FormSection('Pictures', hint: 'The first one is the cover. Each under 2 MB.'),
                PhotoTray(images: _images, onChanged: (v) => setState(() => _images = v), label: 'Pictures'),
                const FormSection('Practical details'),
                Row(
                  children: [
                    Expanded(
                      child: StepField(
                        controller: _minutes,
                        label: 'Duration',
                        hint: '45',
                        suffix: const Padding(
                          padding: EdgeInsets.only(right: 14),
                          child: Align(
                            widthFactor: 1,
                            child: Text('min', style: TextStyle(color: ThColors.muted)),
                          ),
                        ),
                        autofocus: false,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: StepField(
                        controller: _cost,
                        label: 'Estimated cost',
                        prefixText: '₹ ',
                        autofocus: false,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceField<String>(
                        label: 'Difficulty',
                        value: _difficulty,
                        options: _difficulties,
                        onChanged: (v) => setState(() => _difficulty = v),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ChoiceField<String>(
                        label: 'Season',
                        value: _season,
                        options: _seasons,
                        onChanged: (v) => setState(() => _season = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ChoiceField<String>(
                  label: 'Age group',
                  value: _age,
                  options: _ages,
                  onChanged: (v) => setState(() => _age = v),
                ),
                const FormSection('Links', hint: 'Both optional.'),
                StepField(
                  controller: _booking,
                  label: 'Booking link',
                  hint: 'https://',
                  autofocus: false,
                  keyboardType: TextInputType.url,
                ),
                const SizedBox(height: 12),
                StepField(
                  controller: _reference,
                  label: 'Reference',
                  hint: 'The official page, if there is one',
                  autofocus: false,
                  keyboardType: TextInputType.url,
                ),
                if (!widget.trip) ...[
                  const FormSection('Access'),
                  PurchaseAccessFields(
                    purchaseOnly: _purchaseOnly,
                    price: _price,
                    onPurchaseOnlyChanged: (v) => setState(() => _purchaseOnly = v),
                  ),
                ],
              ],
            ),
          ),
          SaveBar(
            label: _editing ? 'Save find' : 'Create find',
            pendingLabel: 'Saving',
            pending: _pending,
            onPressed: () => _save(story),
            error: _error,
          ),
        ],
      ),
    );
  }
}
