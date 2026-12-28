import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/env.dart';
import '../../core/theme.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/person.dart';
import '../../shared/widgets/motion.dart';
import '../account/account_kit.dart';

// ─────────────────────────────── validation ───────────────────────────────

final _handlePattern = RegExp(r'^[a-z0-9]+(?:[_-][a-z0-9]+)*$');

bool isValidHandle(String value) {
  final handle = value.trim();
  return handle.length >= 3 && handle.length <= 30 && _handlePattern.hasMatch(handle);
}

const handleHint = 'Use at least 3 lowercase letters, numbers, or single hyphens';
const consentMessage = 'Agree to the Terms and Privacy Policy to continue';

/// Returns a full https URL, or '' when the text is not a usable web address.
String webAddress(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return '';
  final withScheme =
      RegExp(r'^https?://', caseSensitive: false).hasMatch(trimmed)
          ? trimmed
          : 'https://$trimmed';
  final uri = Uri.tryParse(withScheme);
  if (uri == null || !uri.host.contains('.')) return '';
  if (uri.scheme != 'http' && uri.scheme != 'https') return '';
  return uri.toString();
}

/// Youngest allowed account holder is 13.
DateTime latestBirthDate() {
  final now = DateTime.now();
  return DateTime(now.year - 13, now.month, now.day);
}

String isoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

String prettyDate(String iso) {
  final date = DateTime.tryParse(iso);
  if (date == null) return iso;
  const months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}

const socialPlatforms = <(String, String, String)>[
  ('instagram', 'Instagram', 'instagram.com/you'),
  ('youtube', 'YouTube', 'youtube.com/@you'),
  ('facebook', 'Facebook', 'facebook.com/you'),
  ('linkedin', 'LinkedIn', 'linkedin.com/in/you'),
  ('website', 'Website', 'yoursite.com'),
];

const interests = <(String, IconData)>[
  ('Food', Icons.ramen_dining_outlined),
  ('Cities', Icons.location_city_rounded),
  ('Beaches', Icons.beach_access_outlined),
  ('Hiking', Icons.hiking_rounded),
  ('Mountains', Icons.landscape_outlined),
  ('Temples', Icons.temple_buddhist_outlined),
  ('Cafes', Icons.local_cafe_outlined),
  ('Markets', Icons.storefront_outlined),
  ('Nightlife', Icons.nightlife_rounded),
  ('Photography', Icons.photo_camera_outlined),
  ('Road trips', Icons.directions_car_outlined),
  ('Heritage', Icons.account_balance_outlined),
  ('Wildlife', Icons.pets_outlined),
  ('Boats', Icons.sailing_outlined),
  ('Walking', Icons.directions_walk_rounded),
];

final hobbyChoices = [for (final (name, _) in interests) name];

/// Someone may have written their own.
IconData interestIcon(String name) =>
    interests
        .where((i) => i.$1.toLowerCase() == name.toLowerCase())
        .firstOrNull
        ?.$2 ??
    Icons.explore_outlined;

/// Indian home airports that currently have flight deals.
const homeAirports = <(String, String)>[
  ('BLR', 'Bengaluru'),
  ('BOM', 'Mumbai'),
  ('HYD', 'Hyderabad'),
  ('DEL', 'Delhi'),
  ('MAA', 'Chennai'),
];

Future<void> openLegal(String page) async {
  await launchUrl(
    Uri.parse('${AppEnv.webBaseUrl}/$page'),
    mode: LaunchMode.externalApplication,
  );
}

// ──────────────────────────────── frame ────────────────────────────────────

/// One screen of a multi-step flow: animated progress, directional step
/// transitions, pinned actions, and an error line that shakes.
class OnboardingFrame extends StatefulWidget {
  const OnboardingFrame({
    super.key,
    required this.step,
    required this.total,
    required this.title,
    required this.lead,
    required this.onBack,
    required this.onContinue,
    required this.continueLabel,
    required this.child,
    this.onSkip,
    this.pending = false,
    this.error = '',
    this.pendingLabel,
  });

  final int step;
  final int total;
  final String title;
  final String lead;
  final VoidCallback onBack;
  final VoidCallback onContinue;
  final String continueLabel;
  final String? pendingLabel;
  final VoidCallback? onSkip;
  final bool pending;
  final String error;
  final Widget child;

  @override
  State<OnboardingFrame> createState() => _OnboardingFrameState();
}

class _OnboardingFrameState extends State<OnboardingFrame> {
  var _forward = true;

  @override
  void didUpdateWidget(covariant OnboardingFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.step != oldWidget.step) {
      _forward = widget.step > oldWidget.step;
      FocusScope.of(context).unfocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = (widget.step + 1) / widget.total;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onBack();
      },
      child: Scaffold(
        body: HueStage(
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                      child: Row(
                        children: [
                          HueRoundButton(
                            icon: Icons.arrow_back_ios_new_rounded,
                            label: 'Back',
                            onTap: () {
                              if (!widget.pending) widget.onBack();
                            },
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: TweenAnimationBuilder<double>(
                                tween: Tween(end: progress),
                                duration: ThMotion.slow,
                                curve: ThMotion.outExpo,
                                builder: (context, value, _) => LinearProgressIndicator(
                                  value: value,
                                  minHeight: 6,
                                  backgroundColor: Hue.sand,
                                  valueColor: const AlwaysStoppedAnimation(Hue.brand),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            '${widget.step + 1}/${widget.total}',
                            style: Hue.body(12, color: Hue.muted),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: ThMotion.slow,
                        switchInCurve: ThMotion.outExpo,
                        switchOutCurve: Curves.easeIn,
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.topCenter,
                          children: [...previous, ?current],
                        ),
                        transitionBuilder: (child, animation) {
                          final incoming = child.key == ValueKey(widget.step);
                          final sign = _forward ? 1.0 : -1.0;
                          final offset = Tween<Offset>(
                            begin: Offset(incoming ? 0.12 * sign : -0.12 * sign, 0),
                            end: Offset.zero,
                          ).animate(animation);
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(position: offset, child: child),
                          );
                        },
                        child: SingleChildScrollView(
                          key: ValueKey(widget.step),
                          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.title,
                                style: Hue.display(27),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                widget.lead,
                                style: Hue.body(14, color: Hue.muted, height: 1.45),
                              ),
                              const SizedBox(height: 24),
                              widget.child,
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                      child: Column(
                        children: [
                          HueProblem(widget.error),
                          HueButton(
                            widget.pending
                                ? widget.pendingLabel ?? widget.continueLabel
                                : widget.continueLabel,
                            busy: widget.pending,
                            onPressed: widget.onContinue,
                          ),
                          AnimatedSize(
                            duration: ThMotion.medium,
                            curve: ThMotion.outExpo,
                            child: widget.onSkip == null
                                ? const SizedBox(width: double.infinity)
                                : Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: TextButton(
                                      onPressed: widget.pending ? null : widget.onSkip,
                                      child: const Text('Skip for now'),
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ──────────────────────────────── fields ───────────────────────────────────

/// Autofocuses on mount so the keyboard follows the step.
class StepField extends StatelessWidget {
  const StepField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.autofillHints,
    this.obscure = false,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.onSubmitted,
    this.autofocus = true,
    this.prefixText,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.suffix,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;
  final bool obscure;
  final int? maxLength;
  final int maxLines;
  final int? minLines;
  final VoidCallback? onSubmitted;
  final bool autofocus;
  final String? prefixText;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: autofocus,
      obscureText: obscure,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      maxLength: maxLength,
      maxLines: maxLines,
      minLines: minLines,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixText: prefixText,
        counterText: '',
        suffixIcon: suffix,
      ),
    );
  }
}

/// Password input with a show/hide toggle.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    this.label = 'Password',
    this.newPassword = false,
    this.autofocus = false,
    this.onSubmitted,
    this.textInputAction = TextInputAction.done,
  });

  final TextEditingController controller;
  final String label;
  final bool newPassword;
  final bool autofocus;
  final VoidCallback? onSubmitted;
  final TextInputAction textInputAction;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  var _visible = false;

  @override
  Widget build(BuildContext context) {
    return StepField(
      controller: widget.controller,
      label: widget.label,
      obscure: !_visible,
      autofocus: widget.autofocus,
      textInputAction: widget.textInputAction,
      autofillHints: [
        widget.newPassword ? AutofillHints.newPassword : AutofillHints.password,
      ],
      onSubmitted: widget.onSubmitted,
      suffix: IconButton(
        tooltip: _visible ? 'Hide password' : 'Show password',
        onPressed: () => setState(() => _visible = !_visible),
        icon: AnimatedSwitcher(
          duration: ThMotion.fast,
          child: Icon(
            _visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            key: ValueKey(_visible),
            size: 20,
          ),
        ),
      ),
    );
  }
}

/// Terms / Privacy checkbox with tappable links.
class ConsentRow extends StatelessWidget {
  const ConsentRow({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final link = TextStyle(
      fontWeight: FontWeight.w600,
      color: ThColors.foreground,
      decoration: TextDecoration.underline,
    );
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        HapticFeedback.selectionClick();
        onChanged(!value);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: ThMotion.medium,
              curve: ThMotion.spring,
              margin: const EdgeInsets.only(top: 2),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: value ? ThColors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: value ? ThColors.primary : ThColors.muted,
                  width: 1.6,
                ),
              ),
              child: AnimatedScale(
                scale: value ? 1 : 0,
                duration: ThMotion.medium,
                curve: ThMotion.spring,
                child: const Icon(Icons.check_rounded, size: 16, color: Colors.white),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: TextStyle(color: ThColors.muted, height: 1.5, fontSize: 14),
                  children: [
                    const TextSpan(text: 'I agree to the '),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      child: GestureDetector(
                        onTap: () => openLegal('terms'),
                        child: Text('Terms', style: link),
                      ),
                    ),
                    const TextSpan(text: ' and '),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      child: GestureDetector(
                        onTap: () => openLegal('privacy'),
                        child: Text('Privacy Policy', style: link),
                      ),
                    ),
                    const TextSpan(text: '.'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What someone travels for, up to twelve.
class HobbyChips extends StatelessWidget {
  const HobbyChips({super.key, required this.value, required this.onChanged});

  final List<String> value;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    bool has(String hobby) => value.any((e) => e.toLowerCase() == hobby.toLowerCase());
    return HueChipWrap(
      options: hobbyChoices,
      isSelected: has,
      onTap: (hobby) => onChanged(
        has(hobby)
            ? value.where((e) => e.toLowerCase() != hobby.toLowerCase()).toList()
            : [...value, hobby].take(12).toList(),
      ),
    );
  }
}

/// Tappable field that opens a searchable country sheet.
class CountryPickerField extends StatelessWidget {
  const CountryPickerField({
    super.key,
    required this.countries,
    required this.value,
    required this.onChanged,
    this.label = 'Country',
  });

  final List<CountryItem> countries;
  final String value;
  final ValueChanged<String> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    CountryItem? selected;
    for (final c in countries) {
      if (c.code.toUpperCase() == value.toUpperCase()) selected = c;
    }
    return _PickerTile(
      label: label,
      text: selected == null ? '' : _countryLabel(selected),
      placeholder: countries.isEmpty ? 'Loading countries…' : 'Choose a country',
      icon: Icons.public_rounded,
      onTap: countries.isEmpty
          ? null
          : () async {
              final code = await showCountrySheet(
                context,
                countries: countries,
                selected: {value.toUpperCase()},
                multi: false,
              );
              if (code != null && code.isNotEmpty) onChanged(code.first);
            },
    );
  }
}

/// Multi-select version, shown as removable chips.
class CountryMultiField extends StatelessWidget {
  const CountryMultiField({
    super.key,
    required this.countries,
    required this.value,
    required this.onChanged,
  });

  final List<CountryItem> countries;
  final List<String> value;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    final byCode = {for (final c in countries) c.code.toUpperCase(): c};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PickerTile(
          label: 'Countries',
          text: '',
          placeholder: countries.isEmpty ? 'Loading countries…' : 'Add countries',
          icon: Icons.add_rounded,
          onTap: countries.isEmpty
              ? null
              : () async {
                  final codes = await showCountrySheet(
                    context,
                    countries: countries,
                    selected: value.map((e) => e.toUpperCase()).toSet(),
                    multi: true,
                  );
                  if (codes != null) onChanged(codes);
                },
        ),
        AnimatedSize(
          duration: ThMotion.medium,
          curve: ThMotion.outExpo,
          alignment: Alignment.topLeft,
          child: Padding(
            padding: EdgeInsets.only(top: value.isEmpty ? 0 : 14),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final code in value)
                  Chip(
                    key: ValueKey(code),
                    label: Text(byCode[code.toUpperCase()] == null
                        ? code
                        : _countryLabel(byCode[code.toUpperCase()]!)),
                    deleteIcon: const Icon(Icons.close_rounded, size: 16),
                    onDeleted: () => onChanged(
                      value.where((e) => e.toUpperCase() != code.toUpperCase()).toList(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

String _countryLabel(CountryItem c) => c.flag.isEmpty ? c.name : '${c.flag}  ${c.name}';

Future<List<String>?> showCountrySheet(
  BuildContext context, {
  required List<CountryItem> countries,
  required Set<String> selected,
  required bool multi,
}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => _CountrySheet(countries: countries, selected: selected, multi: multi),
  );
}

class _CountrySheet extends StatefulWidget {
  const _CountrySheet({required this.countries, required this.selected, required this.multi});

  final List<CountryItem> countries;
  final Set<String> selected;
  final bool multi;

  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  late final Set<String> _selected = {...widget.selected};

  // What was chosen on opening comes first. Ticking more does not move rows.
  late final _countries = [
    ...widget.countries.where(_chosen),
    ...widget.countries.where((c) => !_chosen(c)),
  ];
  final _search = TextEditingController();
  final _list = ScrollController();
  String get _query => _search.text;

  @override
  void dispose() {
    _search.dispose();
    _list.dispose();
    super.dispose();
  }

  void _clear() {
    setState(_search.clear);
    if (_list.hasClients) _list.jumpTo(0);
  }

  void _toggle(String code) {
    HapticFeedback.selectionClick();
    final added = _selected.add(code);
    if (!added) _selected.remove(code);
    // Found and ticked: the box is free for the next one.
    if (added && _query.isNotEmpty) return _clear();
    setState(() {});
  }

  bool _chosen(CountryItem c) => widget.selected.contains(c.code.toUpperCase());

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final matches = _countries
        .where((c) => q.isEmpty || c.name.toLowerCase().contains(q) || c.code.toLowerCase() == q)
        .toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.78,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: TextField(
                controller: _search,
                autofocus: false,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search countries',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: _clear,
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
            ),
            // What they have so far, the last one first.
            if (widget.multi && _selected.isNotEmpty)
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: [
                    for (final code in _selected.toList().reversed)
                      Padding(
                        key: ValueKey('chosen $code'),
                        padding: const EdgeInsets.only(right: 8),
                        child: InputChip(
                          label: Text(
                            widget.countries
                                    .where((c) => c.code.toUpperCase() == code)
                                    .map(_countryLabel)
                                    .firstOrNull ??
                                code,
                          ),
                          deleteIcon: const Icon(Icons.close_rounded, size: 16),
                          onDeleted: () => _toggle(code),
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: matches.isEmpty
                  ? const ThEmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No country matches',
                    )
                  : ListView.builder(
                      controller: _list,
                      itemCount: matches.length,
                      itemBuilder: (context, index) {
                        final country = matches[index];
                        final code = country.code.toUpperCase();
                        final on = _selected.contains(code);
                        return ListTile(
                          title: Text(_countryLabel(country)),
                          trailing: AnimatedSwitcher(
                            duration: ThMotion.fast,
                            child: on
                                ? Icon(Icons.check_circle_rounded,
                                    key: ValueKey('on'), color: ThColors.accent)
                                : const SizedBox(key: ValueKey('off'), width: 24),
                          ),
                          onTap: () {
                            if (widget.multi) return _toggle(code);
                            HapticFeedback.selectionClick();
                            Navigator.pop(context, [code]);
                          },
                        );
                      },
                    ),
            ),
            if (widget.multi)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, _selected.toList()),
                  child: Text('Done (${_selected.length})'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class DateOfBirthField extends StatelessWidget {
  const DateOfBirthField({super.key, required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final latest = latestBirthDate();
    return _PickerTile(
      label: 'Date of birth',
      text: value.isEmpty ? '' : prettyDate(value),
      placeholder: 'Choose a date',
      icon: Icons.cake_outlined,
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: DateTime.tryParse(value) ?? DateTime(latest.year - 12, 1, 1),
          firstDate: DateTime(latest.year - 100),
          lastDate: latest,
          helpText: 'Date of birth',
        );
        if (picked != null) onChanged(isoDate(picked));
      },
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.label,
    required this.text,
    required this.placeholder,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String text;
  final String placeholder;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final filled = text.isNotEmpty;
    // Follows the page's fields, so a page can restyle them all at once.
    final fields = Theme.of(context).inputDecorationTheme;
    final muted = fields.labelStyle?.color ?? ThColors.muted;
    final line = fields.enabledBorder?.borderSide.color ?? ThColors.border;
    return Pressable(
      scale: 0.985,
      onTap: onTap,
      child: AnimatedContainer(
        duration: ThMotion.medium,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: fields.fillColor ?? ThColors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: filled
                ? fields.outlineBorder?.color ?? ThColors.foreground.withValues(alpha: 0.35)
                : line,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(fontSize: 12, color: muted)),
                  const SizedBox(height: 3),
                  AnimatedSwitcher(
                    duration: ThMotion.fast,
                    child: Text(
                      filled ? text : placeholder,
                      key: ValueKey(text),
                      style: TextStyle(
                        fontSize: 16,
                        color: filled ? ThColors.foreground : muted.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Icon(icon, color: muted),
          ],
        ),
      ),
    );
  }
}

/// Network + platform pickers for a single social link.
class SocialLinkField extends StatelessWidget {
  const SocialLinkField({
    super.key,
    required this.platform,
    required this.controller,
    required this.onPlatformChanged,
    this.onSubmitted,
  });

  final String platform;
  final TextEditingController controller;
  final ValueChanged<String> onPlatformChanged;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final hint = socialPlatforms
        .firstWhere((e) => e.$1 == platform, orElse: () => socialPlatforms.first)
        .$3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in socialPlatforms)
              ChoiceChip(
                label: Text(p.$2),
                selected: platform == p.$1,
                showCheckmark: false,
                selectedColor: ThColors.primary,
                labelStyle: TextStyle(
                  color: platform == p.$1 ? Colors.white : ThColors.foreground,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) {
                  HapticFeedback.selectionClick();
                  onPlatformChanged(p.$1);
                },
              ),
          ],
        ),
        const SizedBox(height: 16),
        StepField(
          controller: controller,
          label: 'Profile link',
          hint: hint,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.done,
          autofocus: false,
          onSubmitted: onSubmitted,
        ),
      ],
    );
  }
}

// ──────────────────────────────── photos ───────────────────────────────────

/// Picks an image and returns it as a `data:` URL the API accepts.
Future<String?> pickImageDataUrl({bool square = false}) async {
  final picked = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: square ? 800 : 1600,
    maxHeight: square ? 800 : 1600,
    imageQuality: 82,
  );
  if (picked == null) return null;
  final bytes = await picked.readAsBytes();
  final lower = picked.path.toLowerCase();
  final mime = lower.endsWith('.png') ? 'image/png' : 'image/jpeg';
  return 'data:$mime;base64,${base64Encode(bytes)}';
}

class PhotoPickerTile extends StatelessWidget {
  const PhotoPickerTile({
    super.key,
    required this.label,
    required this.dataUrl,
    required this.onChanged,
    this.round = false,
    this.existingUrl = '',
    this.height = 120,
  });

  final String label;
  final String dataUrl;
  final String existingUrl;
  final ValueChanged<String> onChanged;
  final bool round;
  final double height;

  @override
  Widget build(BuildContext context) {
    ImageProvider? image;
    if (dataUrl.startsWith('data:')) {
      image = MemoryImage(base64Decode(dataUrl.substring(dataUrl.indexOf(',') + 1)));
    } else if (existingUrl.isNotEmpty) {
      image = NetworkImage(existingUrl);
    }
    final size = round ? 112.0 : height;
    final fields = Theme.of(context).inputDecorationTheme;
    return Pressable(
      onTap: () async {
        final picked = await pickImageDataUrl(square: round);
        if (picked != null) onChanged(picked);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          AnimatedContainer(
            duration: ThMotion.medium,
            width: round ? size : double.infinity,
            height: size,
            decoration: BoxDecoration(
              color: fields.fillColor ?? ThColors.card,
              shape: round ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: round ? null : BorderRadius.circular(20),
              border: Border.all(color: fields.enabledBorder?.borderSide.color ?? ThColors.border),
              image: image == null ? null : DecorationImage(image: image, fit: BoxFit.cover),
            ),
            child: image == null
                ? Center(
                    child: Icon(
                      Icons.add_a_photo_outlined,
                      color: fields.labelStyle?.color ?? ThColors.muted,
                      size: 28,
                    ),
                  )
                : Align(
                    alignment: round ? Alignment.bottomRight : Alignment.topRight,
                    child: Container(
                      margin: const EdgeInsets.all(8),
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.edit_rounded, size: 14, color: Colors.white),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
