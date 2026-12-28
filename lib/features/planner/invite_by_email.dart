import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'planner_repository.dart';

/// The same rule as the server's.
final _email = RegExp(r'^[^\s@<>",;:]+@[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}$');
final _between = RegExp(r'[\s,;]+');

bool isEmail(String text) => _email.hasMatch(text);

/// The addresses in what was typed or pasted, also
/// `Priya Sen <priya@example.com>`. One with a mistake stays, to be put right.
List<String> emailsIn(String text) => [
  for (final part
      in text
          .toLowerCase()
          .replaceAllMapped(RegExp(r'[^,;\n<]*<([^<>]+)>'), (m) => ' ${m[1]} ')
          .split(_between))
    // Not the names between them.
    if (part.contains(RegExp('[@.]'))) part,
];

/// Emails the invite to one or several people, and says how that went for each.
class InviteByEmail extends ConsumerStatefulWidget {
  const InviteByEmail({super.key, required this.planId, required this.role});
  final String planId;

  /// `editor` or `viewer`.
  final String role;

  static const atOnce = 10;

  @override
  ConsumerState<InviteByEmail> createState() => _InviteByEmailState();
}

class _InviteByEmailState extends ConsumerState<InviteByEmail> {
  final _typed = TextEditingController();
  final _focus = FocusNode();
  String _before = '';
  List<String> _to = [];

  /// Why an address did not go out.
  Map<String, String> _failed = {};
  List<EmailInvite> _done = [];
  String _problem = '';
  bool _busy = false;
  final _why = GlobalKey();

  /// Brings the line that says what is wrong above the keyboard.
  void _showWhy() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final line = _why.currentContext;
    if (line == null || !line.mounted) return;
    Scrollable.ensureVisible(
      line,
      duration: HueMotion.of(line),
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
  });

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _typed.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _write(String text) {
    _typed.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _before = text;
  }

  void _add(Iterable<String> emails) {
    _to = {..._to, ...emails}.toList();
    _problem = '';
  }

  void _changed(String text) {
    // Pasted or filled in by the phone: nothing more is coming.
    final whole = text.length - _before.length > 1;
    _before = text;
    final cut = text.lastIndexOf(RegExp(r'[\s,;>]')) + 1;
    final rest = text.substring(cut);
    if (text.contains('@')) {
      if (whole && (rest.isEmpty || isEmail(rest.toLowerCase()))) {
        _add(emailsIn(text));
        _write('');
      } else if (cut > 0 && text.substring(0, cut).contains('@')) {
        _add(emailsIn(text.substring(0, cut)));
        _write(rest);
      }
    }
    setState(() {});
    if (_to.any((e) => !isEmail(e))) _showWhy();
  }

  /// What is still in the field joins the others.
  void _take() {
    final text = _typed.text.trim();
    if (text.isEmpty) return _focus.unfocus();
    final found = emailsIn(text);
    setState(() {
      _add(found.isEmpty ? [text.toLowerCase()] : found);
      _write('');
    });
    _showWhy();
  }

  void _remove(String email) => setState(() {
    _to = [..._to]..remove(email);
    _failed = {..._failed}..remove(email);
    _problem = '';
  });

  void _edit(String email) {
    if (_typed.text.trim().isNotEmpty) _take();
    _remove(email);
    _write(email);
    _focus.requestFocus();
  }

  Future<void> _send() async {
    if (_typed.text.trim().isNotEmpty) _take();
    if (_to.isEmpty || _to.any((e) => !isEmail(e))) return _showWhy();
    final over = _to.length - InviteByEmail.atOnce;
    if (over > 0) {
      setState(
        () => _problem =
            'You can invite ${InviteByEmail.atOnce} people at a time. Remove $over to send.',
      );
      return _showWhy();
    }
    setState(() {
      _busy = true;
      _failed = {};
      _problem = '';
    });
    try {
      final results = await ref
          .read(planProvider(widget.planId).notifier)
          .inviteByEmail(_to, widget.role);
      if (!mounted) return;
      final open = {
        for (final r in results)
          if (!r.settled) r.email: r.message,
      };
      setState(() {
        _failed = open;
        _to = open.keys.toList();
        final settled = results.where((r) => r.settled).toList();
        _done = [
          ...settled,
          for (final old in _done)
            if (!settled.any((r) => r.email == old.email)) old,
        ];
      });
      // Shows how it went, which is under the keyboard.
      if (open.isEmpty) _focus.unfocus();
    } catch (e) {
      if (mounted) setState(() => _problem = hueError(e));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _showWhy();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final problems = [
      for (final e in _to)
        if (!isEmail(e))
          '$e is not an email address. Tap it to change it.'
        else if (_failed[e] case final why?)
          '$e: $why',
      if (_problem.isNotEmpty) _problem,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedContainer(
          duration: HueMotion.of(context),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Hue.white,
            borderRadius: BorderRadius.circular(31),
            border: Border.all(
              color: _focus.hasFocus ? Hue.ink : Hue.line,
              width: 1.5,
              strokeAlign: BorderSide.strokeAlignOutside,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_to.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final e in _to)
                        _Address(
                          e,
                          key: ValueKey(e),
                          wrong: !isEmail(e) || _failed.containsKey(e),
                          onEdit: _busy ? null : () => _edit(e),
                          onRemove: _busy ? null : () => _remove(e),
                        ),
                    ],
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _typed,
                      focusNode: _focus,
                      enabled: !_busy,
                      // One line would glue pasted lines together.
                      minLines: 1,
                      maxLines: 3,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.email],
                      autocorrect: false,
                      onChanged: _changed,
                      // Instead of closing the keyboard.
                      onEditingComplete: _take,
                      style: Hue.body(15),
                      decoration: InputDecoration(
                        hintText: _to.isEmpty
                            ? 'Invite by email'
                            : 'Add another',
                        hintStyle: Hue.body(15, color: Hue.muted),
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.fromLTRB(
                          14,
                          14,
                          8,
                          14,
                        ),
                      ),
                    ),
                  ),
                  HueButton(
                    'Send',
                    expand: false,
                    busy: _busy,
                    onPressed: _to.isEmpty && !_typed.text.contains('@')
                        ? null
                        : _send,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (problems.isNotEmpty)
          Semantics(
            key: _why,
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Text(
                problems.join('\n'),
                style: Hue.body(13, color: Hue.warn, height: 1.4),
              ),
            ),
          ),
        for (final r in _done)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: Row(
                children: [
                  Icon(
                    r.state == 'sent'
                        ? Icons.check_circle_rounded
                        : Icons.info_outline_rounded,
                    size: 20,
                    color: r.state == 'sent' ? Hue.green : Hue.muted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.body(14, weight: FontWeight.w600),
                        ),
                        Text(r.message, style: Hue.body(12, color: Hue.muted)),
                      ],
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

/// One address that is about to be invited. A tap puts it back in the field.
class _Address extends StatelessWidget {
  const _Address(
    this.email, {
    super.key,
    required this.wrong,
    required this.onEdit,
    required this.onRemove,
  });
  final String email;
  final bool wrong;
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    duration: HueMotion.of(context),
    opacity: onRemove == null ? 0.55 : 1,
    child: Material(
      color: wrong ? Hue.blush : Hue.sand,
      shape: StadiumBorder(
        side: wrong ? BorderSide(color: Hue.warn) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Semantics(
              button: true,
              hint: 'Change it',
              child: InkWell(
                onTap: onEdit,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.only(left: 14),
                  child: Align(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(
                        13,
                        weight: FontWeight.w600,
                        color: wrong ? Hue.warn : Hue.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Remove $email',
            onPressed: onRemove,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            padding: EdgeInsets.zero,
            icon: Icon(
              Icons.close_rounded,
              size: 17,
              color: wrong ? Hue.warn : Hue.ink2,
            ),
          ),
        ],
      ),
    ),
  );
}
