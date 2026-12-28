import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/voice.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'pro.dart';
import 'travel_booking.dart' show tripInput;
import 'trip_mode.dart' show clockProvider;

/// What people ask in the middle of a day.
const onTheWayQuestions = [
  'What now?',
  'I am running late',
  'It is raining',
  'Food nearby',
];

/// One message. The assistant's can carry changes, which stay proposals until
/// the traveler applies them.
class AskMessage {
  AskMessage({required this.me, required this.text, this.changes = const []})
    : picked = {for (var i = 0; i < changes.length; i++) i};
  final bool me;
  final String text;
  final List<TripChange> changes;
  final Set<int> picked;

  /// '' while open, then `applied` or `undone`.
  String state = '';
  String undo = '';
}

/// The conversation per trip, kept while the app is open.
final askChatProvider = Provider.family<List<AskMessage>, String>(
  (ref, planId) => [],
);

/// Niya, the AI trip assistant: ask anything, or say what to change. [listen]
/// opens the microphone right away.
Future<void> showAskTrip(
  BuildContext context,
  PlanView plan, {
  int day = 0,
  String question = '',
  bool listen = false,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: false,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Hue.ground,
  clipBehavior: Clip.antiAlias,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: FractionallySizedBox(
      heightFactor: 0.92,
      child: _AskTrip(plan: plan, day: day, question: question, listen: listen),
    ),
  ),
);

class _AskTrip extends ConsumerStatefulWidget {
  const _AskTrip({
    required this.plan,
    required this.day,
    required this.question,
    required this.listen,
  });
  final PlanView plan;
  final int day;
  final String question;
  final bool listen;

  @override
  ConsumerState<_AskTrip> createState() => _AskTripState();
}

class _AskTripState extends ConsumerState<_AskTrip> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  bool _thinking = false;
  bool _listening = false;
  bool _applying = false;
  String _error = '';
  String _failed = '';

  /// No questions left for today.
  bool _usedUp = false;

  String get _id => widget.plan.summary.id;
  List<AskMessage> get _chat => ref.read(askChatProvider(_id));

  @override
  void initState() {
    super.initState();
    if (widget.question.isNotEmpty) {
      Future.microtask(() {
        if (mounted) _send(widget.question);
      });
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The list is reversed, so its start is the newest message.
  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  });

  Future<void> _send(String raw, {bool again = false}) async {
    final text = raw.trim();
    if (text.isEmpty || _thinking) return;
    final history = [
      for (final m in again ? _chat.take(_chat.length - 1) : _chat)
        (me: m.me, text: m.state == 'applied' ? '${m.text} (applied)' : m.text),
    ];
    setState(() {
      if (!again) _chat.add(AskMessage(me: true, text: text));
      _text.clear();
      _thinking = true;
      _error = '';
    });
    _toEnd();
    try {
      final r = await ref
          .read(plannerRepositoryProvider)
          .ask(
            _id,
            text,
            history: history.length > 8
                ? history.sublist(history.length - 8)
                : history,
            day: widget.day,
            now: _underWay(widget.plan) ? ref.read(clockProvider)() : null,
          );
      _chat.add(AskMessage(me: false, text: r.answer, changes: r.changes));
      ref.invalidate(aiAllowanceProvider);
      if (!mounted) return;
      setState(() => _thinking = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _thinking = false;
        _error = hueError(e);
        // Used up for today: asking again does not help.
        _usedUp = askedOut(e);
        _failed = _usedUp ? '' : text;
      });
    }
    _toEnd();
  }

  Future<void> _change(Future<void> Function() call) async {
    setState(() {
      _applying = true;
      _error = '';
      _failed = '';
    });
    try {
      await call();
    } catch (e) {
      if (mounted) setState(() => _error = hueError(e));
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  Future<void> _apply(AskMessage m) => _change(() async {
    m.undo = await ref.read(planProvider(_id).notifier).applyChanges([
      for (final (i, c) in m.changes.indexed)
        if (m.picked.contains(i)) c,
    ]);
    m.state = 'applied';
  });

  Future<void> _undo(AskMessage m) => _change(() async {
    await ref.read(planProvider(_id).notifier).undo(m.undo);
    m.state = 'undone';
  });

  bool _underWay(PlanView plan) =>
      plan.summary.startedAt.isNotEmpty &&
      !plan.summary.ended &&
      plan.days.any((d) => d.date == ymd(ref.read(clockProvider)()));

  /// The numbers are on a page of their own, not in the chat.
  void _help() {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.push('/trips/plan/$_id/help');
  }

  List<String> _suggestions(PlanView plan) {
    if (_underWay(plan)) return onTheWayQuestions;
    final d = plan.days.where((d) => d.n == widget.day).firstOrNull;
    final empty = plan.days
        .where(
          (d) =>
              !d.home &&
              d.items.every((i) => i.kind == 'Stay' || i.kind == 'Flight'),
        )
        .firstOrNull;
    if (plan.summary.isOver(ref.read(clockProvider)())) {
      return [
        if (empty != null) 'Add what we did on day ${empty.n}',
        if (d != null && d.items.length > 1) 'Change the order of day ${d.n}',
        'Which places did we see?',
      ];
    }
    return [
      if (empty != null) 'Fill day ${empty.n} in ${empty.place}',
      if (d != null && d.items.length > 3) 'Make day ${d.n} more relaxed',
      'What is still to book?',
      if (d != null) 'Where should we eat in ${d.place}?',
      'What should I pack?',
    ].take(4).toList();
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(planProvider(_id)).asData?.value ?? widget.plan;
    final chat = _chat;
    final left = ref.watch(aiAllowanceProvider).asData?.value.left;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
          child: Row(
            children: [
              const NiyaMark(size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Niya', style: Hue.display(21)),
                    Text(
                      left == null || left > 10
                          ? 'Your AI trip assistant. You decide.'
                          : left == 0
                          ? 'No questions left today'
                          : '$left ${left == 1 ? 'question' : 'questions'} left today',
                      style: Hue.body(12, color: Hue.muted),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(Icons.close_rounded, color: Hue.ink),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            controller: _scroll,
            reverse: true,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            children: [
              if (_error.isNotEmpty) _problem(),
              if (_usedUp)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: ProLine(
                    text: 'Twice as many questions a day with Pro',
                    why: 'Your questions for today are used up. Pro gives you twice as many.',
                  ),
                ),
              if (_thinking) const NiyaBubble(me: false, child: NiyaThinking()),
              for (final m in chat.reversed) _message(m),
              if (chat.isEmpty && !_thinking) _welcome(plan),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: TextField(
              controller: _text,
              minLines: 1,
              maxLines: 4,
              maxLength: 600,
              textInputAction: TextInputAction.send,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: _send,
              onChanged: (_) => setState(() {}),
              style: Hue.body(14),
              decoration:
                  tripInput(_listening ? 'Listening' : 'Ask or change anything')
                      .copyWith(
                        suffixIcon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            VoiceButton(
                              controller: _text,
                              auto: widget.listen,
                              maxLength: 600,
                              onChanged: () => setState(() {}),
                              onListening: (on) =>
                                  setState(() => _listening = on),
                            ),
                            IconButton(
                              tooltip: 'Send',
                              onPressed: _thinking || _text.text.trim().isEmpty
                                  ? null
                                  : () => _send(_text.text),
                              icon: Icon(
                                Icons.arrow_upward_rounded,
                                color: _thinking || _text.text.trim().isEmpty
                                    ? Hue.faint
                                    : Hue.green,
                              ),
                            ),
                          ],
                        ),
                      ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _welcome(PlanView plan) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 8),
      Text(
        'Hi, I am Niya. Type or speak, or try one of these.',
        style: Hue.body(15, height: 1.4),
      ),
      const SizedBox(height: 10),
      for (final q in _suggestions(plan)) ...[
        HueCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          onTap: () => _send(q),
          child: Row(
            children: [
              Expanded(
                child: Text(q, style: Hue.body(14, weight: FontWeight.w600)),
              ),
              Icon(
                Icons.arrow_outward_rounded,
                size: 18,
                color: Hue.muted,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
      if (_underWay(plan))
        HueCard(
          color: Hue.blush,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          onTap: _help,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'I need help',
                  style: Hue.body(14, weight: FontWeight.w700, color: Hue.rust),
                ),
              ),
              Icon(Icons.call_rounded, size: 18, color: Hue.rust),
            ],
          ),
        ),
    ],
  );

  Widget _problem() => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            _error,
            style: Hue.body(13, color: Hue.warn, height: 1.4),
          ),
        ),
        if (_failed.isNotEmpty)
          TextButton(
            onPressed: () => _send(_failed, again: true),
            child: Text(
              'Try again',
              style: Hue.body(13, weight: FontWeight.w700, color: Hue.link),
            ),
          ),
      ],
    ),
  );

  Widget _message(AskMessage m) => NiyaBubble(
    me: m.me,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          m.text,
          style: Hue.body(
            14,
            height: 1.5,
            color: m.me ? Colors.white : Hue.ink,
          ),
        ),
        if (m.changes.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (final (i, c) in m.changes.indexed) _changeRow(m, i, c),
          const SizedBox(height: 8),
          if (m.state.isEmpty)
            HueButton(
              m.changes.length == 1
                  ? 'Make this change'
                  : 'Make ${m.picked.length} ${m.picked.length == 1 ? 'change' : 'changes'}',
              busy: _applying,
              onPressed: m.picked.isEmpty ? null : () => _apply(m),
            )
          else
            Row(
              children: [
                Icon(
                  m.state == 'applied'
                      ? Icons.check_circle_rounded
                      : Icons.undo_rounded,
                  size: 18,
                  color: m.state == 'applied' ? Hue.green : Hue.muted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    m.state == 'applied' ? 'Your plan is updated' : 'Undone',
                    style: Hue.body(
                      13,
                      weight: FontWeight.w700,
                      color: m.state == 'applied' ? Hue.green : Hue.muted,
                    ),
                  ),
                ),
                if (m.state == 'applied' && m.undo.isNotEmpty)
                  TextButton(
                    onPressed: _applying ? null : () => _undo(m),
                    child: Text(
                      'Undo',
                      style: Hue.body(13, weight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
        ],
      ],
    ),
  );

  Widget _changeRow(AskMessage m, int i, TripChange c) {
    final open = m.state.isEmpty && !_applying;
    final (icon, color) = switch (c.type) {
      'add' => (Icons.add_circle_outline_rounded, Hue.link),
      'remove' => (Icons.remove_circle_outline_rounded, Hue.warn),
      'move' => (Icons.swap_vert_rounded, Hue.ink2),
      'addPlace' => (Icons.add_location_alt_outlined, Hue.link),
      'removePlace' => (Icons.wrong_location_outlined, Hue.warn),
      _ => (Icons.nights_stay_outlined, Hue.ink2),
    };
    void toggle() => setState(
      () => m.picked.contains(i) ? m.picked.remove(i) : m.picked.add(i),
    );
    return InkWell(
      onTap: open && m.changes.length > 1 ? toggle : null,
      borderRadius: BorderRadius.circular(12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.label,
                    style: Hue.body(
                      13,
                      weight: FontWeight.w600,
                      height: 1.35,
                      color: m.picked.contains(i) ? Hue.ink : Hue.muted,
                    ),
                  ),
                  if (c.unsure || c.way.isNotEmpty)
                    Text(
                      c.unsure ? 'We could not match this on the map' : c.way,
                      style: Hue.body(
                        12,
                        height: 1.35,
                        color: c.unsure ? Hue.warn : Hue.muted,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (m.changes.length > 1 && m.state.isEmpty)
            Checkbox(
              value: m.picked.contains(i),
              activeColor: Hue.brand,
              semanticLabel: c.label,
              onChanged: open ? (_) => toggle() : null,
            ),
        ],
      ),
    );
  }
}

class NiyaBubble extends StatelessWidget {
  const NiyaBubble({super.key, required this.me, required this.child});
  final bool me;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: me ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.only(top: 10),
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * (me ? 0.78 : 0.9),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: me ? Hue.panel : Hue.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: me ? null : Hue.cardShadow,
      ),
      child: IntrinsicWidth(child: child),
    ),
  );
}

/// Used up for today: asking again does not help.
bool askedOut(Object e) =>
    e is DioException &&
    e.response?.statusCode == 429 &&
    hueError(e).contains('today');

/// Niya's face in the app.
class NiyaMark extends StatelessWidget {
  const NiyaMark({super.key, this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: const BoxDecoration(color: Hue.brand, shape: BoxShape.circle),
    child: Icon(
      Icons.auto_awesome_rounded,
      size: size * 0.52,
      color: Colors.white,
    ),
  );
}

class NiyaThinking extends StatelessWidget {
  const NiyaThinking({super.key, this.text = 'Looking at your trip'});
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox(
        width: 14,
        height: 14,
        child: CircularProgressIndicator(strokeWidth: 2, color: Hue.brand),
      ),
      const SizedBox(width: 10),
      Text(text, style: Hue.body(13, color: Hue.ink2)),
    ],
  );
}
