import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;

import '../../core/env.dart';
import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/widgets/motion.dart';
import '../onboarding/onboarding_kit.dart';
import 'pin_picker.dart';
import 'studio_kit.dart';
import 'studio_providers.dart';
import 'studio_repository.dart';

String _previewSlug(String title) {
  final base = title
      .toLowerCase()
      .trim()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return base.isEmpty ? '…' : base;
}

/// Creates or edits a story (creators) or a trip (travelers).
class StoryFormScreen extends ConsumerStatefulWidget {
  const StoryFormScreen({super.key, this.slug, this.trip = false});

  /// When set, edits that story.
  final String? slug;
  final bool trip;

  @override
  ConsumerState<StoryFormScreen> createState() => _StoryFormScreenState();
}

class _StoryFormScreenState extends ConsumerState<StoryFormScreen> {
  final _title = TextEditingController();
  final _summary = TextEditingController();
  final _destination = TextEditingController();
  String _country = '';
  LatLng? _pin;
  TripPlace? _place;
  String _cover = '';
  var _filled = false;
  var _pending = false;
  var _error = '';

  bool get _editing => widget.slug != null;
  String get _noun => widget.trip ? 'trip' : 'story';

  @override
  void dispose() {
    _title.dispose();
    _summary.dispose();
    _destination.dispose();
    super.dispose();
  }

  List<TripPlace> _placesFor(List<TripPlace> places) {
    final current = _place;
    if (current == null) return places;
    final known = places.any(
      (place) =>
          place.name.toLowerCase() == current.name.toLowerCase() &&
          place.country == current.country,
    );
    if (known) return places;
    return [current, ...places];
  }

  Future<void> _pickPin() async {
    final point = await PinPickerScreen.open(
      context,
      start: countryCenter(_country),
      current: _pin,
      title: 'Where is it?',
    );
    if (point != null && mounted) setState(() => _pin = point);
  }

  Future<void> _save() async {
    final slug = widget.slug ??
        StudioRepository.slugify(_title.text, widget.trip ? 'trip' : 'story');
    String? problem;
    if (_title.text.trim().length < 3 ||
        (widget.slug == null && slug.isEmpty)) {
      problem = 'Give the $_noun a title';
    } else if (widget.trip) {
      if (_place == null) problem = 'Choose a destination';
    } else if (_destination.text.trim().isEmpty) {
      problem = 'Where is this $_noun set?';
    } else if (_country.isEmpty) {
      problem = 'Choose the country';
    } else if (_pin == null) {
      problem = 'Drop a pin for the destination';
    } else if (_cover.isEmpty) {
      problem = 'Add a cover picture';
    } else if (_summary.text.trim().isEmpty) {
      problem = 'Add a short summary';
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
      final coverUrl = _cover.isEmpty ? '' : await repo.upload(_cover);
      final place = _place;
      final body = {
        'title': _title.text.trim(),
        'summary': _summary.text.trim(),
        'coverUrl': coverUrl,
        'destination': widget.trip
            ? {
                'name': place!.name,
                'country': place.country,
                'lat': place.lat,
                'lng': place.lng,
              }
            : {
                'name': _destination.text.trim(),
                'country': _country,
                'lat': _pin!.latitude,
                'lng': _pin!.longitude,
              },
      };
      if (_editing) {
        await repo.updateStory(slug, body);
      } else {
        final story = await repo.createStory({'slug': slug, ...body});
        if (!mounted) return;
        refreshStudio(ref);
        HapticFeedback.mediumImpact();
        final saved = story.slug.isEmpty ? slug : story.slug;
        context.pushReplacement(widget.trip ? '/plans/$saved' : '/studio/$saved');
        return;
      }
      refreshStudio(ref);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not save the $_noun'));
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final countries = ref.watch(openCountriesProvider).value ?? const [];
    final places = ref.watch(tripPlacesProvider).value ?? const <TripPlace>[];
    final username = ref.watch(sessionProvider).value?.username ?? '';
    final countryNames = {for (final c in countries) c.code.toUpperCase(): c.name};

    if (_editing && !_filled) {
      final story = ref.watch(myStoryProvider(widget.slug!));
      if (story.isLoading) {
        return Scaffold(appBar: AppBar(title: Text('Edit $_noun')), body: const ThLoading(rows: 3));
      }
      final found = story.value;
      if (found == null) {
        return Scaffold(
          appBar: AppBar(title: Text('Edit $_noun')),
          body: ThEmptyState(
            icon: Icons.search_off_rounded,
            title: 'Not found',
            message: 'That $_noun is not on your desk.',
          ),
        );
      }
      _filled = true;
      _title.text = found.title;
      _summary.text = found.summary;
      _destination.text = found.destination.name;
      _country = found.destination.country.toUpperCase();
      _pin = LatLng(found.destination.lat, found.destination.lng);
      _place = TripPlace(
        name: found.destination.name,
        country: found.destination.country.toUpperCase(),
        lat: found.destination.lat,
        lng: found.destination.lng,
      );
      _cover = found.coverUrl;
    }

    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Edit $_noun' : widget.trip ? 'New trip' : 'New story')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                FadeSlideIn(
                  child: Text(
                    widget.trip
                        ? 'A trip is your private space for finds and day-by-day plans.'
                        : 'A story holds your finds, plans and blogs for one destination.',
                    style: const TextStyle(color: ThColors.muted, height: 1.5),
                  ),
                ),
                const SizedBox(height: 18),
                if (!widget.trip || _editing) ...[
                  FadeSlideIn.index(
                    1,
                    child: PhotoPickerTile(
                      label: 'Cover picture',
                      dataUrl: _cover.startsWith('data:') ? _cover : '',
                      existingUrl: _cover.startsWith('data:') ? '' : mediaUrl(_cover),
                      height: 170,
                      onChanged: (v) => setState(() => _cover = v),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                FadeSlideIn.index(
                  2,
                  child: StepField(
                    controller: _title,
                    label: 'Title',
                    hint: widget.trip ? 'Goa with the cousins' : 'Three slow days in Hampi',
                    autofocus: false,
                    textCapitalization: TextCapitalization.sentences,
                  ),
                ),
                const SizedBox(height: 12),
                if (widget.trip)
                  FadeSlideIn.index(
                    3,
                    child: _DestinationField(
                      place: _place,
                      places: _placesFor(places),
                      countryNames: countryNames,
                      loading: ref.watch(tripPlacesProvider).isLoading && places.isEmpty,
                      onChanged: (place) => setState(() => _place = place),
                    ),
                  )
                else ...[
                  FadeSlideIn.index(
                    3,
                    child: StepField(
                      controller: _destination,
                      label: 'Destination',
                      hint: 'Hampi',
                      autofocus: false,
                      textCapitalization: TextCapitalization.words,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FadeSlideIn.index(
                    4,
                    child: CountryPickerField(
                      countries: countries,
                      value: _country,
                      onChanged: (v) => setState(() => _country = v),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FadeSlideIn.index(
                    5,
                    child: PinTile(pin: _pin, onTap: _pickPin),
                  ),
                ],
                if (!widget.trip || _editing) ...[
                  const SizedBox(height: 12),
                  FadeSlideIn.index(
                    6,
                    child: StepField(
                      controller: _summary,
                      label: 'Summary',
                      autofocus: false,
                      maxLines: 5,
                      minLines: 3,
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.newline,
                      textCapitalization: TextCapitalization.sentences,
                    ),
                  ),
                ],
                if (!_editing && !widget.trip && username.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'It will live at ${AppEnv.webHost}/stories/$username/${_previewSlug(_title.text)}',
                    style: const TextStyle(color: ThColors.muted, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          SaveBar(
            label: _editing ? 'Save changes' : 'Create $_noun',
            pendingLabel: 'Saving',
            pending: _pending,
            onPressed: _save,
            error: _error,
          ),
        ],
      ),
    );
  }
}

class _DestinationField extends StatelessWidget {
  const _DestinationField({
    required this.place,
    required this.places,
    required this.countryNames,
    required this.loading,
    required this.onChanged,
  });

  final TripPlace? place;
  final List<TripPlace> places;
  final Map<String, String> countryNames;
  final bool loading;
  final ValueChanged<TripPlace> onChanged;

  String _label(TripPlace place) {
    final country = countryNames[place.country] ?? place.country;
    return country.isEmpty ? place.name : '${place.name} · $country';
  }

  @override
  Widget build(BuildContext context) {
    final selected = place;
    return Pressable(
      scale: 0.985,
      onTap: loading
          ? null
          : () async {
              final picked = await showModalBottomSheet<TripPlace>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (context) => _DestinationSheet(
                  places: places,
                  selected: selected,
                  label: _label,
                ),
              );
              if (picked != null) onChanged(picked);
            },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: ThColors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected == null
                ? ThColors.border
                : ThColors.foreground.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Destination', style: TextStyle(fontSize: 12, color: ThColors.muted)),
                  const SizedBox(height: 3),
                  Text(
                    loading
                        ? 'Loading destinations…'
                        : selected == null
                            ? 'Search a destination'
                            : _label(selected),
                    style: TextStyle(
                      fontSize: 16,
                      color: selected == null
                          ? ThColors.muted.withValues(alpha: 0.7)
                          : ThColors.foreground,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.expand_more_rounded, color: ThColors.muted),
          ],
        ),
      ),
    );
  }
}

class _DestinationSheet extends StatefulWidget {
  const _DestinationSheet({
    required this.places,
    required this.selected,
    required this.label,
  });

  final List<TripPlace> places;
  final TripPlace? selected;
  final String Function(TripPlace place) label;

  @override
  State<_DestinationSheet> createState() => _DestinationSheetState();
}

class _DestinationSheetState extends State<_DestinationSheet> {
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final matches = widget.places.where((place) {
      if (q.isEmpty) return true;
      return place.name.toLowerCase().contains(q) ||
          place.country.toLowerCase().contains(q) ||
          widget.label(place).toLowerCase().contains(q);
    }).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.78,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: TextField(
                autofocus: true,
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                  hintText: 'Search destinations',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
            ),
            Expanded(
              child: matches.isEmpty
                  ? const ThEmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No destination matches',
                    )
                  : ListView.builder(
                      itemCount: matches.length,
                      itemBuilder: (context, index) {
                        final place = matches[index];
                        final selected = widget.selected?.name == place.name &&
                            widget.selected?.country == place.country;
                        return ListTile(
                          title: Text(place.name),
                          subtitle: Text(widget.label(place).contains('·')
                              ? widget.label(place).split('·').last.trim()
                              : place.country),
                          trailing: selected
                              ? const Icon(Icons.check_circle_rounded, color: ThColors.primary)
                              : null,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.pop(context, place);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
