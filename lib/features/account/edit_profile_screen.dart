import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/env.dart';
import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart';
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
              '/login?next=${Uri.encodeComponent('/account/edit')}',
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
      ? []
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

  /// What is wrong, and with which field. [_field] is empty for the whole page.
  var _error = '';
  var _field = '';
  final _keys = <String, GlobalKey>{};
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

  (String field, String text)? _problem() {
    if (_handleChanged) {
      final wrong = switch (_handleCheck) {
        _HandleCheck.invalid => handleHint,
        _HandleCheck.checking ||
        _HandleCheck.idle => 'Wait for the username check to finish',
        _HandleCheck.taken => 'That username is already taken',
        _HandleCheck.error => 'Could not check that username. Try again.',
        _HandleCheck.available => '',
      };
      if (wrong.isNotEmpty) return ('username', wrong);
    }
    if (_name.text.trim().isEmpty) return ('name', 'Add your name');
    final bio = _bio.text.trim().length;
    if (_creator && bio < 20) {
      return ('bio', 'Write at least a sentence about your trips');
    }
    if (!_creator && bio > 0 && bio < 20) {
      return (
        'bio',
        'Write at least a sentence about yourself, or leave it empty',
      );
    }
    for (final s in _socials) {
      if (s.controller.text.trim().isNotEmpty &&
          webAddress(s.controller.text).isEmpty) {
        return (s.field, 'This link does not look right');
      }
    }
    return null;
  }

  /// Brings the field with the problem into view.
  void _show(String field) => WidgetsBinding.instance.addPostFrameCallback((_) {
    final at = _keys[field]?.currentContext;
    if (at == null || !at.mounted) return;
    Scrollable.ensureVisible(
      at,
      alignment: 0.2,
      duration: HueMotion.of(at, HueMotion.soft),
      curve: HueMotion.curve,
    );
  });

  Future<void> _save() async {
    final problem = _problem();
    if (problem != null) {
      setState(() {
        _field = problem.$1;
        _error = problem.$2;
      });
      _show(problem.$1);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _pending = true;
      _error = _field = '';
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
      : context.go(
          ref.read(sessionProvider).value?.role == SessionRole.tcc
              ? '/creator-account'
              : '/me',
        );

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
    builder: (context, _) {
      final changed = _now != _before;
      return PopScope(
        canPop: !_pending && !changed,
        onPopInvokedWithResult: (gone, _) {
          if (!gone) _leave();
        },
        child: _page(context, changed),
      );
    },
  );

  Widget _page(BuildContext context, bool changed) {
    final countries =
        ref.watch(allCountriesProvider).value ?? const <CountryItem>[];
    final been = {for (final c in countries) c.code.toUpperCase(): c};
    String named(String code) {
      final c = been[code.toUpperCase()];
      return c == null ? code : '${c.flag} ${c.name}'.trim();
    }

    final name = _name.text.trim();
    final existingIntro = _clearIntro ? '' : widget.person.introVideoUrl;
    return HueFormTheme(
      child: HuePage(
        back: true,
        onBack: _leave,
        title: 'Edit profile',
        // Nothing to save: nothing in the way.
        footer: !changed && !_pending
            ? null
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Beside its field, when it has one.
                  HueProblem(_field.isEmpty ? _error : ''),
                  HueButton(
                    _pending ? 'Saving' : 'Save changes',
                    busy: _pending,
                    onPressed: _pending ? null : _save,
                  ),
                ],
              ),
        children: [
          _Face(
            name: name.isEmpty ? widget.person.displayName : name,
            handle: _handle,
            avatar: _avatar,
            avatarUrl: _clearAvatar ? '' : widget.person.avatarUrl,
            cover: _cover,
            coverUrl: widget.person.coverUrl,
            onAvatar: (v) => setState(() {
              _avatar = v;
              _clearAvatar = v.isEmpty && widget.person.avatarUrl.isNotEmpty;
            }),
            onCover: _creator ? (v) => setState(() => _cover = v) : null,
          ),
          HueGroup(
            title: 'About you',
            children: [
              _line(
                'name',
                _name,
                'Name',
                max: 80,
                capitals: TextCapitalization.words,
              ),
              if (_canChangeHandle)
                _line(
                  'username',
                  _username,
                  'Username',
                  prefix: '@',
                  max: 30,
                  formatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_-]')),
                    _LowerCaseFormatter(),
                  ],
                  help: switch (_handleCheck) {
                    _HandleCheck.checking => 'Checking…',
                    _HandleCheck.available => 'Username is available',
                    _ when _creator =>
                      'Your page: ${AppEnv.webHost}/u/${_handle.isEmpty ? '…' : _handle}',
                    _ => 'You can change this once.',
                  },
                  good: _handleCheck == _HandleCheck.available,
                  wrong: switch (_handleCheck) {
                    _HandleCheck.invalid => handleHint,
                    _HandleCheck.taken => 'That username is already taken',
                    _HandleCheck.error => 'Could not check that username',
                    _ => null,
                  },
                ),
              _line(
                'headline',
                _headline,
                'Headline',
                hint: 'One line under your name',
                max: 80,
                capitals: TextCapitalization.sentences,
              ),
              _line(
                'bio',
                _bio,
                'About you',
                hint: _creator
                    ? 'The trips you know best'
                    : 'How you like to travel',
                max: 600,
                lines: 6,
                capitals: TextCapitalization.sentences,
              ),
            ],
          ),
          HueGroup(
            title: 'Your travels',
            children: [
              // A traveler's passport, airport and interests are saved on Me.
              if (_creator)
                HueRow(
                  icon: Icons.public_rounded,
                  title: 'Passport country',
                  value: _country.isEmpty ? 'Choose' : named(_country),
                  onTap: countries.isEmpty
                      ? null
                      : () async {
                          final code = await showCountrySheet(
                            context,
                            countries: countries,
                            selected: {_country.toUpperCase()},
                            multi: false,
                          );
                          if (code != null && code.isNotEmpty && mounted) {
                            setState(() => _country = code.first);
                          }
                        },
                ),
              if (_creator)
                HueRow(
                  icon: Icons.cake_outlined,
                  title: 'Date of birth',
                  value: _dateOfBirth.isEmpty
                      ? 'Choose'
                      : prettyDate(_dateOfBirth),
                  onTap: _pickBirthday,
                ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  HueRow(
                    icon: Icons.flag_outlined,
                    title: 'Countries you have been to',
                    value: _countriesTraveled.isEmpty
                        ? 'Add'
                        : '${_countriesTraveled.length}',
                    onTap: countries.isEmpty
                        ? null
                        : () async {
                            final codes = await showCountrySheet(
                              context,
                              countries: countries,
                              selected: {
                                for (final c in _countriesTraveled)
                                  c.toUpperCase(),
                              },
                              multi: true,
                            );
                            if (codes != null && mounted) {
                              setState(() => _countriesTraveled = codes);
                            }
                          },
                  ),
                  if (_countriesTraveled.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final code in _countriesTraveled)
                            _Tag(named(code)),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (_creator) ...[
            _titled(
              'What you go for',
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
            ),
            HueGroup(
              title: 'On your page',
              children: [
                _IntroVideoRow(
                  hasExisting: existingIntro.isNotEmpty,
                  pickedName: _introName,
                  onPick: _pickIntro,
                  onRemove: () => setState(() {
                    _introData = '';
                    _introName = '';
                    _clearIntro = widget.person.introVideoUrl.isNotEmpty;
                  }),
                ),
                for (final link in _socials)
                  _line(
                    link.field,
                    link.controller,
                    _network(link.platform).$2,
                    hint: _network(link.platform).$3,
                    keyboard: TextInputType.url,
                    onRemove: () => setState(() {
                      _socials.remove(link);
                      // After the field is gone.
                      WidgetsBinding.instance.addPostFrameCallback(
                        (_) => link.controller.dispose(),
                      );
                    }),
                  ),
                if (_socials.length < socialPlatforms.length)
                  HueRow(
                    icon: Icons.add_link_rounded,
                    title: 'Add a link',
                    sub: _socials.isEmpty
                        ? 'Instagram, YouTube or your website'
                        : '',
                    onTap: _addLink,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  (String, String, String) _network(String platform) => socialPlatforms
      .firstWhere((p) => p.$1 == platform, orElse: () => socialPlatforms.last);

  Future<void> _addLink() async {
    final used = {for (final s in _socials) s.platform};
    final pick = await showHueSheet<String>(
      context,
      title: 'Add a link',
      builder: (sheet, _) => HueGroup(
        children: [
          for (final p in socialPlatforms)
            if (!used.contains(p.$1))
              HueRow(
                icon: _networkIcon(p.$1),
                title: p.$2,
                onTap: () => Navigator.of(sheet).pop(p.$1),
              ),
        ],
      ),
    );
    if (pick == null || !mounted) return;
    setState(() => _socials.add(_SocialDraft(pick, '', fresh: true)));
  }

  Future<void> _pickBirthday() async {
    final latest = latestBirthDate();
    final picked = await showHueFarDate(
      context,
      title: 'Date of birth',
      value: DateTime.tryParse(_dateOfBirth) ?? DateTime(latest.year - 12),
      firstYear: latest.year - 100,
      lastYear: latest.year,
    );
    if (picked == null || !mounted) return;
    if (picked.isAfter(latest)) {
      hueToast(context, 'You have to be at least 13 to use Travelhues');
      return;
    }
    setState(() => _dateOfBirth = isoDate(picked));
  }

  bool _likes(String hobby) =>
      _hobbies.any((e) => e.toLowerCase() == hobby.toLowerCase());

  Widget _titled(String title, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: Hue.body(15, weight: FontWeight.w700)),
      const SizedBox(height: 10),
      child,
    ],
  );

  /// One field in a card: its name above, what they wrote under it.
  Widget _line(
    String field,
    TextEditingController controller,
    String label, {
    String hint = '',
    String help = '',
    bool good = false,
    String? wrong,
    String? prefix,
    int? max,
    int lines = 1,
    TextInputType? keyboard,
    TextCapitalization capitals = TextCapitalization.none,
    List<TextInputFormatter>? formatters,
    VoidCallback? onRemove,
  }) {
    final left = max == null ? 99 : max - controller.text.length;
    final said =
        help.isNotEmpty || wrong != null || (_field == field && _error != '');
    return Padding(
      key: _keys.putIfAbsent(field, GlobalKey.new),
      padding: EdgeInsets.only(bottom: said ? 10 : 0),
      child: TextField(
        controller: controller,
        autofocus:
            onRemove != null &&
            _socials.any((s) => s.controller == controller && s.fresh),
        keyboardType: lines > 1 ? TextInputType.multiline : keyboard,
        textInputAction: lines > 1
            ? TextInputAction.newline
            : TextInputAction.next,
        textCapitalization: capitals,
        inputFormatters: formatters,
        autocorrect: capitals != TextCapitalization.none,
        minLines: 1,
        maxLines: lines,
        maxLength: max,
        style: Hue.body(16, height: 1.45),
        onChanged: (_) {
          if (_field == field) setState(() => _error = _field = '');
        },
        decoration: InputDecoration(
          labelText: label,
          labelStyle: Hue.body(15, color: Hue.muted),
          floatingLabelStyle: Hue.body(15, color: Hue.muted),
          floatingLabelBehavior: FloatingLabelBehavior.always,
          hintText: hint.isEmpty ? null : hint,
          hintStyle: Hue.body(16, color: Hue.faint),
          prefixText: prefix,
          prefixStyle: Hue.body(16, color: Hue.muted),
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          helperText: help.isEmpty ? null : help,
          helperMaxLines: 2,
          helperStyle: Hue.body(13, color: good ? Hue.green : Hue.muted),
          errorText: _field == field && _error.isNotEmpty ? _error : wrong,
          errorMaxLines: 2,
          errorStyle: Hue.body(13, color: Hue.warn),
          // Only when it is nearly full.
          counterText: left > 20 ? '' : null,
          suffixIcon: onRemove == null
              ? null
              : IconButton(
                  tooltip: 'Remove $label',
                  onPressed: onRemove,
                  icon: Icon(Icons.close_rounded, size: 20, color: Hue.muted),
                ),
        ),
      ),
    );
  }
}

IconData _networkIcon(String platform) => switch (platform) {
  'instagram' => Icons.photo_camera_outlined,
  'youtube' => Icons.play_circle_outline_rounded,
  'facebook' => Icons.people_outline_rounded,
  'linkedin' => Icons.work_outline_rounded,
  _ => Icons.language_rounded,
};

/// A country they have been to.
class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: Hue.ground,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(text, style: Hue.body(13, color: Hue.ink2)),
  );
}

/// How they look to others: the cover for creators, the photo, and the name as
/// they type it.
class _Face extends StatelessWidget {
  const _Face({
    required this.name,
    required this.handle,
    required this.avatar,
    required this.avatarUrl,
    required this.cover,
    required this.coverUrl,
    required this.onAvatar,
    this.onCover,
  });
  final String name;
  final String handle;

  /// Picked just now, as a data URL.
  final String avatar;
  final String avatarUrl;
  final String cover;
  final String coverUrl;
  final ValueChanged<String> onAvatar;

  /// Null: travelers have no cover.
  final ValueChanged<String>? onCover;

  Future<void> _pickAvatar() async {
    final picked = await pickImageDataUrl(square: true);
    if (picked != null) onAvatar(picked);
  }

  Future<void> _photo(BuildContext context) async {
    if (avatar.isEmpty && avatarUrl.isEmpty) return _pickAvatar();
    final pick = await showHueSheet<String>(
      context,
      title: 'Your photo',
      builder: (sheet, _) => HueGroup(
        children: [
          HueRow(
            icon: Icons.photo_library_outlined,
            title: 'Choose another photo',
            onTap: () => Navigator.of(sheet).pop('pick'),
          ),
          HueRow(
            icon: Icons.delete_outline_rounded,
            title: 'Remove photo',
            warn: true,
            onTap: () => Navigator.of(sheet).pop('remove'),
          ),
        ],
      ),
    );
    if (pick == 'pick') await _pickAvatar();
    if (pick == 'remove') onAvatar('');
  }

  @override
  Widget build(BuildContext context) {
    final photo = Semantics(
      container: true,
      button: true,
      label: 'Change your photo',
      excludeSemantics: true,
      onTap: () => _photo(context),
      child: GestureDetector(
        onTap: () => _photo(context),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Hue.ground,
                shape: BoxShape.circle,
              ),
              child: avatar.startsWith('data:')
                  ? ClipOval(child: _picked(avatar, 100, 100))
                  : HueAvatar(name: name, image: avatarUrl, size: 100),
            ),
            const Positioned(right: 0, bottom: 0, child: _Camera()),
          ],
        ),
      ),
    );
    return Column(
      children: [
        if (onCover == null)
          photo
        else
          Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 54),
                child: _cover(context),
              ),
              photo,
            ],
          ),
        const SizedBox(height: 10),
        Text(
          name,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Hue.display(21),
        ),
        if (handle.isNotEmpty)
          Text(
            '@$handle',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Hue.body(14, color: Hue.muted),
          ),
      ],
    );
  }

  Widget _cover(BuildContext context) {
    Future<void> pick() async {
      final picked = await pickImageDataUrl();
      if (picked != null) onCover!(picked);
    }

    return Semantics(
      container: true,
      button: true,
      label: 'Change your cover',
      excludeSemantics: true,
      onTap: pick,
      child: GestureDetector(
        onTap: pick,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            height: 150,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: Hue.sand),
                if (cover.startsWith('data:'))
                  _picked(cover, null, 150)
                else if (coverUrl.isNotEmpty)
                  CachedNetworkImage(
                    imageUrl: mediaUrl(coverUrl),
                    fit: BoxFit.cover,
                    errorWidget: (_, _, _) => const SizedBox.shrink(),
                  ),
                const Positioned(right: 10, top: 10, child: _Camera()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _picked(String data, double? width, double height) => Image.memory(
    base64Decode(data.substring(data.indexOf(',') + 1)),
    width: width,
    height: height,
    fit: BoxFit.cover,
    gaplessPlayback: true,
  );
}

class _Camera extends StatelessWidget {
  const _Camera();

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(
      color: Hue.panel,
      shape: BoxShape.circle,
      border: Border.all(color: Hue.ground, width: 3),
    ),
    child: const Icon(
      Icons.photo_camera_outlined,
      size: 16,
      color: Colors.white,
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

class _SocialDraft {
  _SocialDraft(this.platform, String url, {this.fresh = false})
    : controller = TextEditingController(text: url);

  /// Its own name: older profiles can have two of one network.
  String get field => 'link-${identityHashCode(this)}';

  /// Added just now, so the keyboard opens.
  final bool fresh;

  final String platform;
  final TextEditingController controller;
}

class _IntroVideoRow extends StatelessWidget {
  const _IntroVideoRow({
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
    return Row(
      children: [
        Expanded(
          child: HueRow(
            icon: has
                ? Icons.play_circle_outline_rounded
                : Icons.videocam_outlined,
            title: 'Intro video',
            sub: pickedName.isNotEmpty
                ? pickedName
                : hasExisting
                ? 'Plays on your photo. Tap to replace it'
                : 'A short clip that plays on your photo, under 8 MB',
            onTap: onPick,
          ),
        ),
        if (has)
          IconButton(
            tooltip: 'Remove intro video',
            onPressed: onRemove,
            icon: Icon(Icons.close_rounded, size: 20, color: Hue.muted),
          ),
      ],
    );
  }
}
