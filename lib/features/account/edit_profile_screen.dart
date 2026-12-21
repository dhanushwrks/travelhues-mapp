import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/models/person.dart';
import '../../shared/people_repository.dart';
import '../../shared/widgets/motion.dart';
import '../creators/creator_profile_screen.dart';
import '../explore/explore_screen.dart';
import '../onboarding/onboarding_kit.dart';
import '../onboarding/waitlist_screen.dart';
import 'account_screen.dart';

/// Edit the signed-in person's profile (traveler or creator).
class EditProfileScreen extends ConsumerWidget {
  const EditProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: me.when(
        loading: () => const ThLoading(rows: 3),
        error: (e, _) => ThEmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load your profile',
          message: apiErrorMessage(e),
        ),
        data: (person) => person == null
            ? ThEmptyState(
                icon: Icons.lock_outline_rounded,
                title: 'Sign in to edit your profile',
                message: 'The saved sign-in expired, so your profile could not be loaded.',
                action: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(180, 48)),
                  onPressed: () => context.push(
                    '/login/user?next=${Uri.encodeComponent('/account/edit')}',
                  ),
                  child: const Text('Sign in'),
                ),
              )
            : _EditForm(person: person),
      ),
    );
  }
}

class _EditForm extends ConsumerStatefulWidget {
  const _EditForm({required this.person});

  final Person person;

  @override
  ConsumerState<_EditForm> createState() => _EditFormState();
}

enum _HandleCheck { idle, invalid, checking, available, taken, error }

const _maxIntroBytes = 8000000;

class _EditFormState extends ConsumerState<_EditForm> {
  late final _username = TextEditingController(text: widget.person.username);
  late final _name = TextEditingController(text: widget.person.displayName);
  late final _headline = TextEditingController(text: widget.person.headline);
  late final _bio = TextEditingController(text: widget.person.bio);
  late final List<_SocialDraft> _socials = widget.person.socials.isEmpty
      ? [_SocialDraft('instagram', '')]
      : [for (final s in widget.person.socials) _SocialDraft(s.platform, s.url)];
  late var _country = widget.person.country;
  late var _airport = widget.person.homeAirport.toUpperCase();
  late var _dateOfBirth = widget.person.dateOfBirth;
  late var _hobbies = [...widget.person.hobbies];
  late var _countriesTraveled = [...widget.person.countriesTraveled];
  var _avatar = '';
  var _cover = '';
  var _introData = '';
  var _introName = '';
  var _clearIntro = false;
  var _pending = false;
  var _error = '';
  var _handleCheck = _HandleCheck.idle;
  Timer? _handleTimer;
  var _handleRequest = 0;

  bool get _creator => widget.person.isCreator;
  bool get _canChangeHandle => widget.person.canChangeUsername || _creator;
  String get _handle => _username.text.trim().toLowerCase();
  bool get _handleChanged => _canChangeHandle && _handle != widget.person.username;

  @override
  void initState() {
    super.initState();
    _username.addListener(_onHandleChanged);
  }

  @override
  void dispose() {
    _handleTimer?.cancel();
    for (final c in [_username, _name, _headline, _bio]) {
      c.dispose();
    }
    for (final s in _socials) {
      s.controller.dispose();
    }
    super.dispose();
  }

  void _onHandleChanged() {
    _handleTimer?.cancel();
    final request = ++_handleRequest;
    if (!_handleChanged) {
      setState(() => _handleCheck = _HandleCheck.idle);
      return;
    }
    if (!isValidHandle(_handle)) {
      setState(() => _handleCheck = _HandleCheck.invalid);
      return;
    }
    setState(() => _handleCheck = _HandleCheck.checking);
    _handleTimer = Timer(const Duration(milliseconds: 700), () async {
      try {
        final free = await ref.read(peopleRepositoryProvider).usernameAvailable(_handle);
        if (!mounted || request != _handleRequest) return;
        setState(() => _handleCheck = free ? _HandleCheck.available : _HandleCheck.taken);
      } catch (_) {
        if (!mounted || request != _handleRequest) return;
        setState(() => _handleCheck = _HandleCheck.error);
      }
    });
  }

  Future<void> _pickIntro() async {
    final file = await ImagePicker().pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(seconds: 60),
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    if (bytes.length > _maxIntroBytes) {
      setState(() => _error =
          'That clip is ${(bytes.length / 1000000).toStringAsFixed(1)} MB. Intro videos must be under 8 MB.');
      return;
    }
    final lower = file.name.toLowerCase();
    final mime = lower.endsWith('.webm')
        ? 'video/webm'
        : lower.endsWith('.mov')
            ? 'video/quicktime'
            : 'video/mp4';
    setState(() {
      _error = '';
      _introData = 'data:$mime;base64,${base64Encode(bytes)}';
      _introName = '${file.name} · ${(bytes.length / 1000000).toStringAsFixed(1)} MB';
      _clearIntro = false;
    });
  }

  String? _problem() {
    if (_handleChanged) {
      switch (_handleCheck) {
        case _HandleCheck.invalid:
          return handleHint;
        case _HandleCheck.checking:
        case _HandleCheck.idle:
          return 'Wait for the username check to finish';
        case _HandleCheck.taken:
          return 'That username is already taken';
        case _HandleCheck.error:
          return 'Could not check that username. Try again.';
        case _HandleCheck.available:
          break;
      }
    }
    if (_name.text.trim().isEmpty) return 'Add your name';
    if (_creator && _bio.text.trim().length < 20) {
      return 'Write at least a sentence about your trips';
    }
    if (!_creator && _bio.text.trim().isNotEmpty && _bio.text.trim().length < 20) {
      return 'Write at least a sentence about yourself, or leave it empty';
    }
    for (final s in _socials) {
      if (s.controller.text.trim().isNotEmpty && webAddress(s.controller.text).isEmpty) {
        return 'One of your links does not look right';
      }
    }
    return null;
  }

  Future<void> _save() async {
    final problem = _problem();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _pending = true;
      _error = '';
    });
    final oldHandle = widget.person.username;
    try {
      final next = await ref.read(peopleRepositoryProvider).updateMe({
        if (_handleChanged) 'username': _handle,
        'displayName': _name.text.trim(),
        'headline': _headline.text.trim(),
        if (_creator || _bio.text.trim().isNotEmpty) 'bio': _bio.text.trim(),
        if (_country.isNotEmpty) 'country': _country,
        if (!_creator) 'homeAirport': _airport,
        if (_creator && _dateOfBirth.isNotEmpty) 'dateOfBirth': _dateOfBirth,
        'hobbies': _hobbies,
        'countriesTraveled': _countriesTraveled,
        if (_creator)
          'socials': [
            for (final s in _socials)
              if (s.controller.text.trim().isNotEmpty)
                {'platform': s.platform, 'url': webAddress(s.controller.text)},
          ],
        if (_avatar.isNotEmpty) 'avatarDataUrl': _avatar,
        if (_cover.isNotEmpty) 'coverDataUrl': _cover,
        if (_creator && _clearIntro) 'introVideoUrl': '',
        if (_creator && !_clearIntro && _introData.isNotEmpty) 'introVideoDataUrl': _introData,
      });
      final session = ref.read(sessionProvider).value;
      if (session != null) {
        await ref.read(sessionProvider.notifier).save(
              accessToken: session.token,
              role: session.role,
              username: next.username.isEmpty ? session.username : next.username,
              displayName: next.displayName,
            );
      }
      ref.invalidate(meProvider);
      ref.invalidate(exploreProvider);
      ref.invalidate(profileProvider(oldHandle));
      if (next.username.isNotEmpty) ref.invalidate(profileProvider(next.username));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Profile saved')));
      context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not save your profile'));
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final countries = ref.watch(allCountriesProvider).value ?? const <CountryItem>[];
    var i = 0;
    Widget stagger(Widget child) => FadeSlideIn.index(i++, child: child);
    final existingIntro = _clearIntro ? '' : widget.person.introVideoUrl;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              stagger(
                Align(
                  alignment: Alignment.centerLeft,
                  child: PhotoPickerTile(
                    label: 'Profile photo',
                    round: true,
                    dataUrl: _avatar,
                    existingUrl: mediaUrl(widget.person.avatarUrl),
                    onChanged: (v) => setState(() => _avatar = v),
                  ),
                ),
              ),
              if (_creator) ...[
                const SizedBox(height: 20),
                stagger(
                  PhotoPickerTile(
                    label: 'Cover',
                    dataUrl: _cover,
                    existingUrl: mediaUrl(widget.person.coverUrl),
                    onChanged: (v) => setState(() => _cover = v),
                  ),
                ),
                const SizedBox(height: 20),
                stagger(
                  _IntroVideoTile(
                    hasExisting: existingIntro.isNotEmpty,
                    pickedName: _introName,
                    onPick: _pickIntro,
                    onRemove: () => setState(() {
                      _introData = '';
                      _introName = '';
                      _clearIntro = widget.person.introVideoUrl.isNotEmpty;
                    }),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              if (_canChangeHandle) ...[
                stagger(
                  StepField(
                    controller: _username,
                    label: 'Username',
                    prefixText: '@',
                    autofocus: false,
                    maxLength: 30,
                    autofillHints: const [AutofillHints.username],
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_-]')),
                      _LowerCaseFormatter(),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 4),
                  child: _HandleStatus(
                    check: _handleCheck,
                    hint: _creator
                        ? 'Your page lives at travelhues.com/u/${_handle.isEmpty ? '…' : _handle}'
                        : 'You can change this once.',
                  ),
                ),
                const SizedBox(height: 14),
              ],
              stagger(
                StepField(
                  controller: _name,
                  label: 'Name',
                  autofocus: false,
                  maxLength: 80,
                  textCapitalization: TextCapitalization.words,
                ),
              ),
              const SizedBox(height: 14),
              stagger(
                StepField(
                  controller: _headline,
                  label: 'Headline',
                  hint: 'One line under your name',
                  autofocus: false,
                  maxLength: 80,
                ),
              ),
              const SizedBox(height: 14),
              stagger(
                StepField(
                  controller: _bio,
                  label: 'About you',
                  autofocus: false,
                  maxLines: 6,
                  minLines: 3,
                  maxLength: 600,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textCapitalization: TextCapitalization.sentences,
                ),
              ),
              const SizedBox(height: 14),
              stagger(
                CountryPickerField(
                  countries: countries,
                  value: _country,
                  label: 'Passport country',
                  onChanged: (v) => setState(() => _country = v),
                ),
              ),
              if (_creator) ...[
                const SizedBox(height: 14),
                stagger(
                  DateOfBirthField(
                    value: _dateOfBirth,
                    onChanged: (v) => setState(() => _dateOfBirth = v),
                  ),
                ),
              ],
              if (!_creator) ...[
                const SizedBox(height: 24),
                const _SectionLabel('Home airport', hint: 'Flight deals start from here'),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final a in homeAirports)
                      ChoiceChip(
                        label: Text('${a.$2} (${a.$1})'),
                        selected: _airport == a.$1,
                        showCheckmark: false,
                        selectedColor: ThColors.primary,
                        labelStyle: TextStyle(
                          color: _airport == a.$1 ? Colors.white : ThColors.foreground,
                          fontWeight: FontWeight.w600,
                        ),
                        onSelected: (on) => setState(() => _airport = on ? a.$1 : ''),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 24),
              const _SectionLabel('What you go for'),
              HobbyChips(value: _hobbies, onChanged: (v) => setState(() => _hobbies = v)),
              const SizedBox(height: 24),
              const _SectionLabel('Countries you have been'),
              CountryMultiField(
                countries: countries,
                value: _countriesTraveled,
                onChanged: (v) => setState(() => _countriesTraveled = v),
              ),
              if (_creator) ...[
                const SizedBox(height: 24),
                const _SectionLabel('Your links', hint: 'Shown on your public page'),
                for (var index = 0; index < _socials.length; index++)
                  _SocialRow(
                    key: ObjectKey(_socials[index]),
                    draft: _socials[index],
                    taken: {
                      for (final s in _socials)
                        if (!identical(s, _socials[index])) s.platform,
                    },
                    onPlatformChanged: (v) => setState(() => _socials[index].platform = v),
                    onRemove: () => setState(() {
                      final removed = _socials.removeAt(index);
                      removed.controller.dispose();
                      if (_socials.isEmpty) _socials.add(_SocialDraft('instagram', ''));
                    }),
                  ),
                if (_socials.length < socialPlatforms.length)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => setState(() {
                        final used = _socials.map((s) => s.platform).toSet();
                        final free = socialPlatforms.firstWhere((p) => !used.contains(p.$1));
                        _socials.add(_SocialDraft(free.$1, ''));
                      }),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add a link'),
                    ),
                  ),
              ],
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedMessage(message: _error),
                PendingButton(
                  label: 'Save changes',
                  pendingLabel: 'Saving',
                  pending: _pending,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _LowerCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    return newValue.copyWith(text: newValue.text.toLowerCase());
  }
}

class _HandleStatus extends StatelessWidget {
  const _HandleStatus({required this.check, required this.hint});

  final _HandleCheck check;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final (text, color) = switch (check) {
      _HandleCheck.idle => (hint, ThColors.muted),
      _HandleCheck.invalid => (handleHint, ThColors.primary),
      _HandleCheck.checking => ('Checking…', ThColors.muted),
      _HandleCheck.available => ('Username is available', const Color(0xFF1F8A4C)),
      _HandleCheck.taken => ('That username is already taken', ThColors.primary),
      _HandleCheck.error => ('Could not check that username', ThColors.primary),
    };
    return AnimatedSwitcher(
      duration: ThMotion.fast,
      child: Text(text, key: ValueKey(text), style: TextStyle(color: color, fontSize: 12)),
    );
  }
}

class _SocialDraft {
  _SocialDraft(this.platform, String url) : controller = TextEditingController(text: url);

  String platform;
  final TextEditingController controller;
}

class _SocialRow extends StatelessWidget {
  const _SocialRow({
    super.key,
    required this.draft,
    required this.taken,
    required this.onPlatformChanged,
    required this.onRemove,
  });

  final _SocialDraft draft;
  final Set<String> taken;
  final ValueChanged<String> onPlatformChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final current = socialPlatforms.firstWhere(
      (p) => p.$1 == draft.platform,
      orElse: () => socialPlatforms.last,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 128,
            child: DropdownButtonFormField<String>(
              initialValue: current.$1,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Network'),
              items: [
                for (final p in socialPlatforms)
                  if (p.$1 == current.$1 || !taken.contains(p.$1))
                    DropdownMenuItem(value: p.$1, child: Text(p.$2)),
              ],
              onChanged: (v) {
                if (v != null) onPlatformChanged(v);
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: StepField(
              controller: draft.controller,
              label: 'Link',
              hint: current.$3,
              keyboardType: TextInputType.url,
              autofocus: false,
            ),
          ),
          IconButton(
            tooltip: 'Remove link',
            onPressed: onRemove,
            icon: const Icon(Icons.close_rounded, color: ThColors.muted),
          ),
        ],
      ),
    );
  }
}

class _IntroVideoTile extends StatelessWidget {
  const _IntroVideoTile({
    required this.hasExisting,
    required this.pickedName,
    required this.onPick,
    required this.onRemove,
  });

  final bool hasExisting;
  final String pickedName;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final has = hasExisting || pickedName.isNotEmpty;
    final status = pickedName.isNotEmpty
        ? pickedName
        : hasExisting
            ? 'Your intro video is on your page'
            : 'A short clip that plays on your avatar. MP4, MOV or WebM, under 8 MB.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Introduction video', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          decoration: BoxDecoration(
            color: ThColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: ThColors.border),
          ),
          child: Row(
            children: [
              Icon(
                has ? Icons.play_circle_fill_rounded : Icons.videocam_outlined,
                color: has ? ThColors.primary : ThColors.muted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  status,
                  style: TextStyle(color: has ? ThColors.foreground : ThColors.muted, fontSize: 13),
                ),
              ),
              TextButton(onPressed: onPick, child: Text(has ? 'Replace' : 'Add')),
              if (has)
                IconButton(
                  tooltip: 'Remove intro video',
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline_rounded, color: ThColors.muted),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {this.hint = ''});

  final String text;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          if (hint.isNotEmpty)
            Text(hint, style: const TextStyle(color: ThColors.muted, fontSize: 13)),
        ],
      ),
    );
  }
}
