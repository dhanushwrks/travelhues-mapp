import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/env.dart';
import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/person.dart';
import '../../shared/people_repository.dart';
import '../creators/creator_profile_screen.dart';
import '../explore/explore_screen.dart';
import '../onboarding/onboarding_kit.dart';
import '../onboarding/waitlist_screen.dart';
import 'account_kit.dart';
import 'account_screen.dart';

/// Edit the signed-in person's profile (traveler or creator).
class EditProfileScreen extends ConsumerWidget {
  const EditProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider);
    final person = me.value;
    if (person != null) return _EditForm(person: person);
    return HuePage(
      back: true,
      title: 'Edit profile',
      children: me.when(
        skipLoadingOnReload: true,
        loading: () => const [HueLoading(height: 120), HueLoading(height: 240)],
        error: (e, _) => [
          HueError(error: e, onRetry: () => ref.invalidate(meProvider)),
        ],
        data: (_) => [
          Text(
            'Your sign-in ran out. Sign in again to edit your profile.',
            style: Hue.body(15, color: Hue.ink2, height: 1.45),
          ),
          HueButton(
            'Sign in',
            onPressed: () => context.push(
              '/login/user?next=${Uri.encodeComponent('/account/edit')}',
            ),
          ),
        ],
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
      : [
          for (final s in widget.person.socials)
            _SocialDraft(s.platform, s.url),
        ];
  late var _country = widget.person.country;
  late var _dateOfBirth = widget.person.dateOfBirth;
  late var _hobbies = [...widget.person.hobbies];
  late var _countriesTraveled = [...widget.person.countriesTraveled];
  var _avatar = '';
  var _clearAvatar = false;
  var _cover = '';
  var _introData = '';
  var _introName = '';
  var _clearIntro = false;
  var _pending = false;
  var _error = '';
  var _handleCheck = _HandleCheck.idle;
  Timer? _handleTimer;
  var _handleRequest = 0;

  /// Everything on the page, to tell whether leaving would lose something.
  String get _now => jsonEncode([
    for (final c in [_username, _name, _headline, _bio]) c.text.trim(),
    for (final s in _socials)
      if (s.controller.text.trim().isNotEmpty)
        [s.platform, s.controller.text.trim()],
    [_country, _dateOfBirth, _hobbies, _countriesTraveled],
    [_avatar.length, _clearAvatar, _cover.length, _introName, _clearIntro],
  ]);
  late final String _before;

  bool get _creator => widget.person.isCreator;
  bool get _canChangeHandle => widget.person.canChangeUsername || _creator;
  String get _handle => _username.text.trim().toLowerCase();
  bool get _handleChanged =>
      _canChangeHandle && _handle != widget.person.username;

  @override
  void initState() {
    super.initState();
    _before = _now;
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
        final free = await ref
            .read(peopleRepositoryProvider)
            .usernameAvailable(_handle);
        if (!mounted || request != _handleRequest) return;
        setState(
          () =>
              _handleCheck = free ? _HandleCheck.available : _HandleCheck.taken,
        );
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
      setState(
        () => _error =
            'That clip is ${(bytes.length / 1000000).toStringAsFixed(1)} MB. Intro videos must be under 8 MB.',
      );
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
      _introName =
          '${file.name} · ${(bytes.length / 1000000).toStringAsFixed(1)} MB';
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
    if (!_creator &&
        _bio.text.trim().isNotEmpty &&
        _bio.text.trim().length < 20) {
      return 'Write at least a sentence about yourself, or leave it empty';
    }
    for (final s in _socials) {
      if (s.controller.text.trim().isNotEmpty &&
          webAddress(s.controller.text).isEmpty) {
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
        if (_bio.text.trim() != widget.person.bio.trim())
          'bio': _bio.text.trim(),
        if (_creator && _country.isNotEmpty) 'country': _country,
        if (_creator && _dateOfBirth.isNotEmpty) 'dateOfBirth': _dateOfBirth,
        if (_creator) 'hobbies': _hobbies,
        'countriesTraveled': _countriesTraveled,
        if (_creator)
          'socials': [
            for (final s in _socials)
              if (s.controller.text.trim().isNotEmpty)
                {'platform': s.platform, 'url': webAddress(s.controller.text)},
          ],
        if (_avatar.isNotEmpty || _clearAvatar) 'avatarDataUrl': _avatar,
        if (_cover.isNotEmpty) 'coverDataUrl': _cover,
        if (_creator && _clearIntro) 'introVideoUrl': '',
        if (_creator && !_clearIntro && _introData.isNotEmpty)
          'introVideoDataUrl': _introData,
      });
      final session = ref.read(sessionProvider).value;
      if (session != null) {
        await ref
            .read(sessionProvider.notifier)
            .save(
              accessToken: session.token,
              role: session.role,
              username: next.username.isEmpty
                  ? session.username
                  : next.username,
              displayName: next.displayName,
            );
      }
      ref.invalidate(meProvider);
      ref.invalidate(exploreProvider);
      ref.invalidate(profileProvider(oldHandle));
      if (next.username.isNotEmpty) {
        ref.invalidate(profileProvider(next.username));
      }
      if (!mounted) return;
      hueToast(context, 'Profile saved');
      _back();
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = apiErrorMessage(e, 'Could not save your profile'),
        );
      }
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  void _back() => context.canPop()
      ? context.pop()
      : context.go(_creator ? '/creator-account' : '/me');

  Future<void> _leave() async {
    if (_pending) return;
    if (_now == _before) return _back();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave without saving?'),
        content: const Text('Your changes will be lost.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) _back();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      _username,
      _name,
      _headline,
      _bio,
      for (final s in _socials) s.controller,
    ]),
    builder: (_, page) => PopScope(
      canPop: !_pending && _now == _before,
      onPopInvokedWithResult: (gone, _) {
        if (!gone) _leave();
      },
      child: page!,
    ),
    child: _page(context),
  );

  Widget _page(BuildContext context) {
    final countries =
        ref.watch(allCountriesProvider).value ?? const <CountryItem>[];
    final existingIntro = _clearIntro ? '' : widget.person.introVideoUrl;
    return HueFormTheme(
      child: HuePage(
        back: true,
        onBack: _leave,
        title: 'Edit profile',
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            HueProblem(_error),
            HueButton(
              _pending ? 'Saving' : 'Save changes',
              busy: _pending,
              onPressed: _pending ? null : _save,
            ),
          ],
        ),
        children: [
          Center(
            child: _AvatarPicker(
              name: widget.person.displayName,
              dataUrl: _avatar,
              existingUrl: _clearAvatar ? '' : widget.person.avatarUrl,
              onChanged: (v) => setState(() {
                _avatar = v;
                _clearAvatar = v.isEmpty && widget.person.avatarUrl.isNotEmpty;
              }),
            ),
          ),
          if (_creator) ...[
            PhotoPickerTile(
              label: 'Cover',
              dataUrl: _cover,
              existingUrl: mediaUrl(widget.person.coverUrl),
              onChanged: (v) => setState(() => _cover = v),
            ),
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
          ],
          _section('About you', [
            if (_canChangeHandle)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StepField(
                    controller: _username,
                    label: 'Username',
                    prefixText: '@',
                    autofocus: false,
                    maxLength: 30,
                    autofillHints: const [AutofillHints.username],
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'[a-zA-Z0-9_-]'),
                      ),
                      _LowerCaseFormatter(),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6, left: 4),
                    child: _HandleStatus(
                      check: _handleCheck,
                      hint: _creator
                          ? 'Your page lives at ${AppEnv.webHost}/u/${_handle.isEmpty ? '…' : _handle}'
                          : 'You can change this once.',
                    ),
                  ),
                ],
              ),
            StepField(
              controller: _name,
              label: 'Name',
              autofocus: false,
              maxLength: 80,
              textCapitalization: TextCapitalization.words,
            ),
            StepField(
              controller: _headline,
              label: 'Headline',
              hint: 'One line under your name',
              autofocus: false,
              maxLength: 80,
            ),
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
          ]),
          _section(_creator ? 'How you travel' : 'Where you have been', [
            // A traveler's passport, airport and interests are saved on Me.
            if (_creator)
              CountryPickerField(
                countries: countries,
                value: _country,
                label: 'Passport country',
                onChanged: (v) => setState(() => _country = v),
              ),
            if (_creator)
              DateOfBirthField(
                value: _dateOfBirth,
                onChanged: (v) => setState(() => _dateOfBirth = v),
              ),
            CountryMultiField(
              countries: countries,
              value: _countriesTraveled,
              onChanged: (v) => setState(() => _countriesTraveled = v),
            ),
          ]),
          if (_creator)
            _section('What you go for', [
              HueChipWrap(
                options: hobbyChoices,
                isSelected: _likes,
                onTap: (hobby) => setState(() {
                  _hobbies = _likes(hobby)
                      ? _hobbies
                            .where(
                              (e) => e.toLowerCase() != hobby.toLowerCase(),
                            )
                            .toList()
                      : [..._hobbies, hobby].take(12).toList();
                }),
              ),
            ]),
          if (_creator)
            _section('Your links', [
              for (var index = 0; index < _socials.length; index++)
                _SocialRow(
                  key: ObjectKey(_socials[index]),
                  draft: _socials[index],
                  taken: {
                    for (final s in _socials)
                      if (!identical(s, _socials[index])) s.platform,
                  },
                  onPlatformChanged: (v) =>
                      setState(() => _socials[index].platform = v),
                  onRemove: () => setState(() {
                    final removed = _socials.removeAt(index);
                    removed.controller.dispose();
                    if (_socials.isEmpty) {
                      _socials.add(_SocialDraft('instagram', ''));
                    }
                  }),
                ),
              if (_socials.length < socialPlatforms.length)
                HueButton(
                  'Add a link',
                  icon: Icons.add_rounded,
                  secondary: true,
                  onPressed: () => setState(() {
                    final used = _socials.map((s) => s.platform).toSet();
                    final free = socialPlatforms.firstWhere(
                      (p) => !used.contains(p.$1),
                    );
                    _socials.add(_SocialDraft(free.$1, ''));
                  }),
                ),
            ], hint: 'Shown on your public page'),
        ],
      ),
    );
  }

  bool _likes(String hobby) =>
      _hobbies.any((e) => e.toLowerCase() == hobby.toLowerCase());

  Widget _section(String title, List<Widget> children, {String hint = ''}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Hue.body(15, weight: FontWeight.w700)),
          if (hint.isNotEmpty)
            Text(hint, style: Hue.body(13, color: Hue.muted)),
          const SizedBox(height: 10),
          for (final (i, c) in children.indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            c,
          ],
        ],
      );
}

/// The round photo with a camera on it: tap to change, or take it off.
class _AvatarPicker extends StatelessWidget {
  const _AvatarPicker({
    required this.name,
    required this.dataUrl,
    required this.existingUrl,
    required this.onChanged,
  });
  final String name;
  final String dataUrl;
  final String existingUrl;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      _photo(),
      if (dataUrl.isNotEmpty || existingUrl.isNotEmpty)
        TextButton(
          onPressed: () => onChanged(''),
          child: Text(
            'Remove photo',
            style: Hue.body(14, weight: FontWeight.w600, color: Hue.warn),
          ),
        ),
    ],
  );

  Widget _photo() => Semantics(
    button: true,
    label: 'Change your photo',
    excludeSemantics: true,
    child: GestureDetector(
      onTap: () async {
        final picked = await pickImageDataUrl(square: true);
        if (picked != null) onChanged(picked);
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (dataUrl.startsWith('data:'))
            ClipOval(
              child: Image.memory(
                base64Decode(dataUrl.substring(dataUrl.indexOf(',') + 1)),
                width: 104,
                height: 104,
                fit: BoxFit.cover,
              ),
            )
          else
            HueAvatar(name: name, image: existingUrl, size: 104),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Hue.ink,
                shape: BoxShape.circle,
                border: Border.all(color: Hue.ground, width: 3),
              ),
              child: const Icon(
                Icons.photo_camera_outlined,
                size: 17,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _LowerCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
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
      _HandleCheck.idle => (hint, Hue.muted),
      _HandleCheck.invalid => (handleHint, Hue.warn),
      _HandleCheck.checking => ('Checking…', Hue.muted),
      _HandleCheck.available => ('Username is available', Hue.green),
      _HandleCheck.taken => ('That username is already taken', Hue.warn),
      _HandleCheck.error => ('Could not check that username', Hue.warn),
    };
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 160),
      child: Text(
        text,
        key: ValueKey(text),
        style: Hue.body(13, color: color),
      ),
    );
  }
}

class _SocialDraft {
  _SocialDraft(this.platform, String url)
    : controller = TextEditingController(text: url);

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
            width: 148,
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
            icon: const Icon(Icons.close_rounded, color: Hue.muted),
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
        Text(
          'Introduction video',
          style: Hue.body(15, weight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          decoration: BoxDecoration(
            color: Hue.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Hue.line),
          ),
          child: Row(
            children: [
              Icon(
                has ? Icons.play_circle_fill_rounded : Icons.videocam_outlined,
                color: has ? Hue.link : Hue.muted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  status,
                  style: Hue.body(13, color: has ? Hue.ink : Hue.muted),
                ),
              ),
              TextButton(
                onPressed: onPick,
                child: Text(has ? 'Replace' : 'Add'),
              ),
              if (has)
                IconButton(
                  tooltip: 'Remove intro video',
                  onPressed: onRemove,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Hue.muted,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
