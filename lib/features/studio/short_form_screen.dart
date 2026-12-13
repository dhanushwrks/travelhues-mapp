import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../shared/models/story.dart';
import '../../shared/widgets/motion.dart';
import '../hues/hues_screen.dart';
import '../onboarding/onboarding_kit.dart';
import 'studio_kit.dart';
import 'studio_providers.dart';
import 'studio_repository.dart';

/// The API stores uploaded video up to 8 MB.
const _maxVideoBytes = 8000000;

/// Posts a short (a vertical clip) to Hues.
class ShortFormScreen extends ConsumerStatefulWidget {
  const ShortFormScreen({super.key, this.initialStorySlug});

  /// Preselects a story, e.g. when adding a story's highlight from its desk.
  final String? initialStorySlug;

  @override
  ConsumerState<ShortFormScreen> createState() => _ShortFormScreenState();
}

class _ShortFormScreenState extends ConsumerState<ShortFormScreen> {
  final _caption = TextEditingController();
  final _videoLink = TextEditingController();
  String? _country;
  String? _storySlug;
  String _attach = 'story';
  String? _itemId;
  String _videoData = '';
  String _videoName = '';
  var _pending = false;
  var _error = '';

  @override
  void initState() {
    super.initState();
    final slug = widget.initialStorySlug;
    if (slug != null && slug.isNotEmpty) {
      _storySlug = slug;
      ref.listenManual(myStoriesProvider, (_, next) {
        final story = next.value?.where((s) => s.slug == slug).firstOrNull;
        if (story != null && _country == null && story.destination.country.isNotEmpty) {
          setState(() => _country = story.destination.country.toUpperCase());
        }
      }, fireImmediately: true);
    }
  }

  @override
  void dispose() {
    _caption.dispose();
    _videoLink.dispose();
    super.dispose();
  }

  Future<void> _pickVideo() async {
    final file = await ImagePicker().pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(seconds: 60),
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    if (bytes.length > _maxVideoBytes) {
      showNote(
        context,
        'That clip is ${(bytes.length / 1000000).toStringAsFixed(1)} MB. Uploads are limited to 8 MB, '
        'so pick a shorter one or paste a link instead.',
      );
      return;
    }
    final name = file.name.toLowerCase();
    final mime = name.endsWith('.webm')
        ? 'video/webm'
        : name.endsWith('.mov')
            ? 'video/quicktime'
            : 'video/mp4';
    setState(() {
      _videoData = 'data:$mime;base64,${base64Encode(bytes)}';
      _videoName = '${file.name} · ${(bytes.length / 1000000).toStringAsFixed(1)} MB';
      _videoLink.clear();
    });
  }

  Future<void> _post() async {
    final link = _videoLink.text.trim();
    String? problem;
    if (_caption.text.trim().isEmpty) {
      problem = 'Add a caption';
    } else if (_videoData.isEmpty && !RegExp(r'^https?://\S+$').hasMatch(link)) {
      problem = 'Pick a clip or paste a direct video link';
    } else if (_country == null) {
      problem = 'Choose a country';
    } else if (_storySlug != null && _attach != 'story' && _itemId == null) {
      problem = 'Choose what to attach';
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
      final videoUrl = _videoData.isEmpty ? link : await repo.upload(_videoData);
      await repo.createGlimpse({
        'caption': _caption.text.trim(),
        'videoUrl': videoUrl,
        'country': _country,
        'link': _storySlug == null
            ? null
            : switch (_attach) {
                'itinerary' => {'kind': 'itinerary', 'storySlug': _storySlug, 'itinerarySlug': _itemId},
                'spot' => {'kind': 'spot', 'storySlug': _storySlug, 'spotId': _itemId},
                _ => {'kind': 'story', 'storySlug': _storySlug},
              },
      });
      ref.invalidate(huesProvider);
      if (_storySlug != null) ref.invalidate(storyHighlightProvider(_storySlug!));
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      context.pop();
      showNote(context, 'Short posted to Hues');
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not post the short'));
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final countries = ref.watch(openCountriesProvider).value ?? const [];
    final stories = (ref.watch(myStoriesProvider).value ?? const <Story>[]).where((s) => !s.archived).toList();
    final story = stories.where((s) => s.slug == _storySlug).firstOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('New short')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                const FadeSlideIn(
                  child: Text(
                    'A short video for Hues. You can point it at a story, a plan or a find.',
                    style: TextStyle(color: ThColors.muted, height: 1.5),
                  ),
                ),
                const SizedBox(height: 18),
                StepField(
                  controller: _caption,
                  label: 'Caption',
                  hint: 'Sunrise over the ghats',
                  autofocus: false,
                  maxLength: 140,
                  maxLines: 3,
                  minLines: 2,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const FormSection('Video', hint: 'Upload a clip up to 8 MB, or paste a direct mp4 / webm link.'),
                Pressable(
                  onTap: _pickVideo,
                  child: AnimatedContainer(
                    duration: ThMotion.medium,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: ThColors.card,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: _videoData.isEmpty ? ThColors.border : ThColors.primary.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _videoData.isEmpty ? Icons.video_library_outlined : Icons.check_circle_rounded,
                          color: _videoData.isEmpty ? ThColors.muted : ThColors.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _videoData.isEmpty ? 'Choose a clip from your gallery' : _videoName,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (_videoData.isNotEmpty)
                          IconButton(
                            tooltip: 'Remove',
                            onPressed: () => setState(() {
                              _videoData = '';
                              _videoName = '';
                            }),
                            icon: const Icon(Icons.close_rounded),
                          ),
                      ],
                    ),
                  ),
                ),
                if (_videoData.isEmpty) ...[
                  const SizedBox(height: 12),
                  StepField(
                    controller: _videoLink,
                    label: 'Or a video link',
                    hint: 'https://',
                    autofocus: false,
                    keyboardType: TextInputType.url,
                  ),
                ],
                const FormSection('Details'),
                ChoiceField<String>(
                  label: 'Country',
                  value: _country,
                  options: [for (final c in countries) c.code],
                  labelOf: (code) => countries.firstWhere((c) => c.code == code).name,
                  emptyLabel: countries.isEmpty ? 'No countries are open' : 'Choose one',
                  onChanged: (v) => setState(() => _country = v),
                ),
                const SizedBox(height: 12),
                ChoiceField<String>(
                  label: 'Link to a story',
                  value: _storySlug,
                  options: [for (final s in stories) s.slug],
                  labelOf: (slug) => stories.firstWhere((s) => s.slug == slug).title,
                  emptyLabel: 'No link',
                  onChanged: (v) => setState(() {
                    _storySlug = v;
                    _attach = 'story';
                    _itemId = null;
                    final picked = stories.where((s) => s.slug == v).firstOrNull;
                    if (_country == null && picked != null && picked.destination.country.isNotEmpty) {
                      _country = picked.destination.country.toUpperCase();
                    }
                  }),
                ),
                if (story != null) ...[
                  const SizedBox(height: 12),
                  ChoiceField<String>(
                    label: 'Attach',
                    value: _attach,
                    options: const ['story', 'itinerary', 'spot'],
                    labelOf: (v) => switch (v) {
                      'itinerary' => 'A plan',
                      'spot' => 'A find',
                      _ => 'The story',
                    },
                    emptyLabel: 'The story',
                    onChanged: (v) => setState(() {
                      _attach = v ?? 'story';
                      _itemId = null;
                    }),
                  ),
                  if (_attach == 'itinerary') ...[
                    const SizedBox(height: 12),
                    ChoiceField<String>(
                      label: 'Plan',
                      value: _itemId,
                      options: [for (final p in story.itineraries.where((p) => !p.archived)) p.slug],
                      labelOf: (slug) => story.itineraries.firstWhere((p) => p.slug == slug).title,
                      emptyLabel: 'Choose one',
                      onChanged: (v) => setState(() => _itemId = v),
                    ),
                  ],
                  if (_attach == 'spot') ...[
                    const SizedBox(height: 12),
                    ChoiceField<String>(
                      label: 'Find',
                      value: _itemId,
                      options: [for (final s in story.spots.where((s) => !s.archived)) s.id],
                      labelOf: (id) => story.spots.firstWhere((s) => s.id == id).title,
                      emptyLabel: 'Choose one',
                      onChanged: (v) => setState(() => _itemId = v),
                    ),
                  ],
                ],
              ],
            ),
          ),
          SaveBar(
            label: 'Post short',
            pendingLabel: 'Posting',
            pending: _pending,
            onPressed: _post,
            error: _error,
          ),
        ],
      ),
    );
  }
}
