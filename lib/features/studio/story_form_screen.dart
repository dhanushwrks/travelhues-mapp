import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/widgets/motion.dart';
import '../onboarding/onboarding_kit.dart';
import 'pin_picker.dart';
import 'studio_kit.dart';
import 'studio_providers.dart';
import 'studio_repository.dart';

String _slugifyTitle(String title) => title
    .toLowerCase()
    .trim()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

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
    final slug = widget.slug ?? _slugifyTitle(_title.text);
    String? problem;
    if (_title.text.trim().length < 3 || slug.isEmpty) {
      problem = 'Give the $_noun a title';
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
      final coverUrl = await repo.upload(_cover);
      final body = {
        'title': _title.text.trim(),
        'summary': _summary.text.trim(),
        'coverUrl': coverUrl,
        'destination': {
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
    final username = ref.watch(sessionProvider).value?.username ?? '';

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
                if (!_editing && !widget.trip && username.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'It will live at travelhues.com/stories/$username/${_slugifyTitle(_title.text).isEmpty ? '…' : _slugifyTitle(_title.text)}',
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
