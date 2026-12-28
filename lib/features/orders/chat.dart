import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../creator_studio/studio_api.dart';
import '../planner/attachments.dart' show openExternal;
import 'order_files.dart';
import 'order_labels.dart';
import 'order_live.dart';
import 'orders_repository.dart';

/// One line of a conversation, from either side.
class ChatLine {
  const ChatLine({
    required this.key,
    required this.mine,
    this.body = '',
    this.tag = '',
    this.at,
    this.files = const [],
    this.outgoing,
  });
  final String key;
  final bool mine;
  final String body;

  /// What kind of line it is, over the words: "Priority DM", "Asked for files".
  final String tag;
  final DateTime? at;
  final List<Json> files;

  /// Set while it is not on the server.
  final Outgoing? outgoing;
}

/// The question, what was asked for, every message and what is on its way.
List<ChatLine> chatLines(
  Json order,
  List<Json> messages,
  List<Outgoing> outbox, {
  bool withQuestion = true,
}) {
  final creator = order.s('role') == 'creator';
  final me = order.m(creator ? 'creator' : 'buyer').s('id');
  final question = order.m('details').s('question');
  final ask = order.m('fileAsk');
  final askedAt = orderTime(ask, 'askedAt');
  final sent = {for (final m in messages) m.s('id')};
  final lines = [
    if (withQuestion && question.isNotEmpty)
      ChatLine(
        key: 'question',
        mine: !creator,
        tag: 'Priority DM',
        body: question,
        at: orderTime(order, 'paidAt') ?? orderTime(order, 'createdAt'),
      ),
    for (final (i, m) in messages.indexed)
      ChatLine(
        key: m.s('id').isEmpty ? '$i' : m.s('id'),
        mine: m.s('senderId') == me,
        body: m.s('body'),
        at: orderTime(m, 'createdAt'),
        files: [
          for (final f in m.l('attachments'))
            if (f.s('id').isNotEmpty) f,
        ],
      ),
  ];
  // While it is open, the traveller has it on the card they send files from.
  if (ask.isNotEmpty && (creator || ask['open'] != true)) {
    final line = ChatLine(
      key: 'ask',
      mine: creator,
      tag: creator ? 'You asked for files' : 'Asked for files',
      body: ask.s('note'),
      at: askedAt,
    );
    final after = askedAt == null
        ? -1
        : lines.indexWhere((l) => l.at?.isAfter(askedAt) ?? false);
    lines.insert(after < 0 ? lines.length : after, line);
  }
  return [
    ...lines,
    for (final m in outbox)
      if (!sent.contains(m.id))
        ChatLine(key: m.id, mine: true, body: m.body, at: m.at, outgoing: m),
  ];
}

/// The bubbles, newest at the bottom.
class ChatThread extends ConsumerStatefulWidget {
  const ChatThread({
    super.key,
    required this.order,
    required this.messages,
    this.withQuestion = true,
    this.scrolls = true,
    this.below = const [],
    this.onRemoveFile,
  });
  final Json order;
  final List<Json> messages;
  final bool withQuestion;

  /// False inside a page that scrolls itself.
  final bool scrolls;

  /// Under the newest message.
  final List<Widget> below;
  final void Function(Json file)? onRemoveFile;

  @override
  ConsumerState<ChatThread> createState() => _ChatThreadState();
}

class _ChatThreadState extends ConsumerState<ChatThread> {
  final _scroll = ScrollController();
  bool _up = false;

  /// What was there when the page opened stands still. Newer ones rise in.
  Set<String>? _old;

  String get _id => widget.order.s('id');

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final up = _scroll.offset > 320;
      if (up != _up) setState(() => _up = up);
    });
    // What they send themselves is always shown.
    ref.listenManual(orderOutboxProvider(_id), (before, now) {
      if (now.length > (before?.length ?? 0) && _scroll.hasClients) {
        _down();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _down() =>
      _scroll.animateTo(0, duration: HueMotion.soft, curve: HueMotion.curve);

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final lines = chatLines(
      widget.order,
      widget.messages,
      ref.watch(orderOutboxProvider(_id)),
      withQuestion: widget.withQuestion,
    );
    final typing = ref.watch(orderTypingProvider(_id));
    final old = _old ??= {for (final l in lines) l.key};
    final lastMine = lines.lastIndexWhere((l) => l.mine && l.outgoing == null);
    final seenAt = orderTime(widget.order, 'seenAt');
    final rows = <Widget>[];
    for (final (i, line) in lines.indexed) {
      final before = i == 0 ? null : lines[i - 1];
      final after = i == lines.length - 1 ? null : lines[i + 1];
      final day = line.at == null ? '' : chatDay(line.at!, now);
      if (day.isNotEmpty &&
          (before?.at == null || chatDay(before!.at!, now) != day)) {
        rows.add(_Day(day, key: ValueKey('day-${line.key}')));
      }
      final ends = after == null || !_together(line, after);
      rows.add(
        _Rise(
          key: ValueKey(line.key),
          // A sent message takes the place of the one on its way.
          play: line.outgoing != null || !old.contains(line.key),
          onDone: () => old.add(line.key),
          child: _Bubble(
            orderId: _id,
            line: line,
            starts: before == null || !_together(before, line),
            ends: ends,
            state: line.outgoing != null
                ? (line.outgoing!.failed ? '' : 'Sending')
                : i == lastMine && line.at != null
                ? (seenAt != null && !seenAt.isBefore(line.at!)
                      ? 'Seen'
                      : 'Sent')
                : '',
            onRemoveFile: line.mine ? widget.onRemoveFile : null,
          ),
        ),
      );
    }
    if (typing) rows.add(const _Typing(key: ValueKey('typing')));
    rows.addAll(widget.below);
    if (!widget.scrolls) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      );
    }
    return Stack(
      children: [
        // Short ones start at the top, long ones open at the newest message.
        Align(
          alignment: Alignment.topCenter,
          child: ListView.builder(
            key: const ValueKey('chat'),
            controller: _scroll,
            reverse: true,
            shrinkWrap: true,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            itemCount: rows.length,
            findChildIndexCallback: (key) {
              final at = rows.indexWhere((w) => w.key == key);
              return at < 0 ? null : rows.length - 1 - at;
            },
            itemBuilder: (_, i) => rows[rows.length - 1 - i],
          ),
        ),
        Positioned(
          right: 14,
          bottom: 12,
          child: AnimatedScale(
            scale: _up ? 1 : 0,
            duration: HueMotion.of(context),
            child: HueRoundButton(
              icon: Icons.arrow_downward_rounded,
              label: 'Newest message',
              badge: widget.order.i('unread'),
              onTap: _down,
            ),
          ),
        ),
      ],
    );
  }

  /// One after the other from the same person, so they are drawn as one.
  static bool _together(ChatLine a, ChatLine b) =>
      a.mine == b.mine &&
      a.tag.isEmpty &&
      b.tag.isEmpty &&
      (a.at == null ||
          b.at == null ||
          b.at!.difference(a.at!).inMinutes.abs() < 5);
}

class _Day extends StatelessWidget {
  const _Day(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Center(
      child: Text(
        text,
        style: Hue.body(12, weight: FontWeight.w600, color: Hue.muted),
      ),
    ),
  );
}

class _Bubble extends ConsumerWidget {
  const _Bubble({
    required this.orderId,
    required this.line,
    required this.starts,
    required this.ends,
    required this.state,
    this.onRemoveFile,
  });
  final String orderId;
  final ChatLine line;
  final bool starts;
  final bool ends;
  final String state;
  final void Function(Json file)? onRemoveFile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = line.mine;
    final failed = line.outgoing?.failed ?? false;
    final ink = mine ? Colors.white : Hue.ink;
    const big = Radius.circular(18), small = Radius.circular(6);
    final time = line.at == null ? '' : timeLabel(line.at!);
    final under = failed
        ? 'Not sent. Tap to try again.'
        : ends || state == 'Seen' || state == 'Sending'
        ? [time, state].where((v) => v.isNotEmpty).join(' · ')
        : '';
    final outbox = ref.read(orderOutboxProvider(orderId).notifier);
    return Semantics(
      label: [
        mine ? 'You' : 'They',
        if (state.isNotEmpty) state.toLowerCase(),
      ].join(', '),
      child: Padding(
        padding: EdgeInsets.only(top: starts ? 8 : 2),
        child: Column(
          crossAxisAlignment: mine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: failed ? () => outbox.retry(line.outgoing!) : null,
              onLongPress: line.body.isEmpty
                  ? null
                  : () {
                      Clipboard.setData(ClipboardData(text: line.body));
                      hueToast(context, 'Copied');
                    },
              child: Container(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * .78,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: mine ? Hue.panel : Hue.white,
                  border: mine ? null : Border.all(color: Hue.hair),
                  borderRadius: BorderRadius.only(
                    topLeft: !mine && !starts ? small : big,
                    bottomLeft: !mine && !ends ? small : big,
                    topRight: mine && !starts ? small : big,
                    bottomRight: mine && !ends ? small : big,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (line.tag.isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: line.body.isEmpty ? 0 : 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              line.key == 'ask'
                                  ? Icons.attach_file_rounded
                                  : Icons.bolt_rounded,
                              size: 15,
                              color: mine ? Hue.peach : Hue.link,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                line.tag,
                                style: Hue.body(
                                  12,
                                  weight: FontWeight.w700,
                                  color: mine ? Hue.peach : Hue.link,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (line.body.isNotEmpty) _Words(line.body, color: ink),
                    for (final f in line.files)
                      OrderFileTile(
                        orderId: orderId,
                        file: f,
                        color: ink,
                        onRemove: onRemoveFile == null
                            ? null
                            : () => onRemoveFile!(f),
                      ),
                  ],
                ),
              ),
            ),
            if (under.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 3, 6, 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: InkWell(
                        onTap: failed
                            ? () => outbox.retry(line.outgoing!)
                            : null,
                        child: Text(
                          under,
                          style: Hue.body(
                            11,
                            weight: failed ? FontWeight.w600 : FontWeight.w400,
                            color: failed ? Hue.warn : Hue.muted,
                          ),
                        ),
                      ),
                    ),
                    if (failed)
                      InkWell(
                        onTap: () => outbox.drop(line.outgoing!),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          child: Text(
                            'Delete',
                            style: Hue.body(
                              11,
                              weight: FontWeight.w600,
                              color: Hue.muted,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The words, with links that open.
class _Words extends StatefulWidget {
  const _Words(this.text, {required this.color});
  final String text;
  final Color color;

  @override
  State<_Words> createState() => _WordsState();
}

class _WordsState extends State<_Words> {
  static final _link = RegExp(r'https?://[^\s<>"]+[^\s<>".,;:!?)\]]');
  final _taps = <TapGestureRecognizer>[];

  void _clear() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final style = Hue.body(15, height: 1.42, color: widget.color);
    final spans = <InlineSpan>[];
    var at = 0;
    for (final m in _link.allMatches(widget.text)) {
      final url = m[0]!;
      final tap = TapGestureRecognizer()
        ..onTap = () => openExternal(context, url);
      _taps.add(tap);
      spans
        ..add(TextSpan(text: widget.text.substring(at, m.start)))
        ..add(
          TextSpan(
            text: url,
            recognizer: tap,
            style: TextStyle(
              decoration: TextDecoration.underline,
              decorationColor: widget.color,
            ),
          ),
        );
      at = m.end;
    }
    if (spans.isEmpty) return Text(widget.text, style: style);
    spans.add(TextSpan(text: widget.text.substring(at)));
    return Text.rich(TextSpan(children: spans), style: style);
  }
}

/// A new message comes up from below, once.
class _Rise extends StatefulWidget {
  const _Rise({
    super.key,
    required this.play,
    required this.onDone,
    required this.child,
  });
  final bool play;
  final VoidCallback onDone;
  final Widget child;

  @override
  State<_Rise> createState() => _RiseState();
}

class _RiseState extends State<_Rise> with SingleTickerProviderStateMixin {
  late final _move = AnimationController(
    vsync: this,
    duration: HueMotion.soft,
    value: widget.play ? 0 : 1,
  );
  late final _in = CurvedAnimation(parent: _move, curve: HueMotion.curve);

  @override
  void initState() {
    super.initState();
    widget.onDone();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (HueMotion.still(context)) {
      _move.value = 1;
    } else if (_move.value == 0 && !_move.isAnimating) {
      _move.forward();
    }
  }

  @override
  void dispose() {
    _in.dispose();
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
    sizeFactor: _in,
    alignment: Alignment.topCenter,
    // As wide as the page, so each side keeps to its own edge.
    child: FadeTransition(
      opacity: _in,
      child: SizedBox(width: double.infinity, child: widget.child),
    ),
  );
}

/// Three dots while the other one writes.
class _Typing extends StatefulWidget {
  const _Typing({super.key});

  @override
  State<_Typing> createState() => _TypingState();
}

class _TypingState extends State<_Typing> with SingleTickerProviderStateMixin {
  late final _beat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    HueMotion.still(context) ? _beat.stop() : _beat.repeat();
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'They are writing',
    child: Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        decoration: BoxDecoration(
          color: Hue.white,
          border: Border.all(color: Hue.hair),
          borderRadius: BorderRadius.circular(18),
        ),
        child: AnimatedBuilder(
          animation: _beat,
          builder: (_, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 3; i++)
                Container(
                  width: 7,
                  height: 7,
                  margin: EdgeInsets.only(left: i == 0 ? 0 : 5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color.lerp(
                      Hue.line,
                      Hue.muted,
                      // Each dot is a little later than the one before.
                      1 - (((_beat.value - i * .18) % 1) * 2 - 1).abs(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// What was written and not sent, kept while the app is open.
final _drafts = <String, String>{};

/// Where they write. [onAsk]: a creator can ask for a file from here.
class ChatComposer extends ConsumerStatefulWidget {
  const ChatComposer({
    super.key,
    required this.orderId,
    required this.hint,
    this.onAsk,
  });
  final String orderId;
  final String hint;
  final VoidCallback? onAsk;

  @override
  ConsumerState<ChatComposer> createState() => _ChatComposerState();
}

class _ChatComposerState extends ConsumerState<ChatComposer> {
  late final _text = TextEditingController(text: _drafts[widget.orderId]);
  DateTime _told = DateTime(2000);

  @override
  void initState() {
    super.initState();
    _text.addListener(_changed);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _changed() {
    final text = _text.text;
    if (text == (_drafts[widget.orderId] ?? '')) return;
    text.isEmpty
        ? _drafts.remove(widget.orderId)
        : _drafts[widget.orderId] = text;
    setState(() {});
    final now = DateTime.now();
    if (text.trim().isEmpty || now.difference(_told).inSeconds < 4) return;
    _told = now;
    ref.read(ordersRepositoryProvider).typing(widget.orderId).ignore();
  }

  void _send() {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.lightImpact();
    ref.read(orderOutboxProvider(widget.orderId).notifier).send(text);
    _told = DateTime(2000);
    _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _text.text.trim().isNotEmpty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (widget.onAsk != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 2, right: 2),
            child: IconButton(
              tooltip: 'Ask for files',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: Icon(Icons.attach_file_rounded, color: Hue.ink),
              onPressed: widget.onAsk,
            ),
          ),
        Expanded(
          child: TextField(
            key: const ValueKey('order-reply'),
            controller: _text,
            minLines: 1,
            maxLines: 6,
            maxLength: 4000,
            textCapitalization: TextCapitalization.sentences,
            style: Hue.body(15, height: 1.35),
            decoration: InputDecoration(
              hintText: widget.hint,
              hintStyle: Hue.body(15, color: Hue.muted),
              counterText: '',
              filled: true,
              fillColor: Hue.white,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 14,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide(color: Hue.line),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide(color: Hue.ink, width: 1.4),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Semantics(
            button: true,
            enabled: ready,
            label: 'Send',
            excludeSemantics: true,
            onTap: ready ? _send : null,
            child: AnimatedContainer(
              duration: HueMotion.of(context),
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ready ? Hue.brand : Hue.sand,
              ),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: ready ? _send : null,
                  child: Icon(
                    Icons.arrow_upward_rounded,
                    size: 22,
                    color: ready ? Colors.white : Hue.muted,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Tells the other side what was read, while this page is in front.
class ReadsOrder extends ConsumerStatefulWidget {
  const ReadsOrder({super.key, required this.id, required this.child});
  final String id;
  final Widget child;

  @override
  ConsumerState<ReadsOrder> createState() => _ReadsOrderState();
}

class _ReadsOrderState extends ConsumerState<ReadsOrder> {
  late final AppLifecycleListener _app;
  bool _awake = true;
  bool _told = false;

  @override
  void initState() {
    super.initState();
    _app = AppLifecycleListener(
      onHide: () => _awake = false,
      onShow: () {
        _awake = true;
        _look();
      },
    );
    // The order is often here before this page is.
    ref.listenManual(
      orderProvider(widget.id),
      (_, _) => _look(),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _app.dispose();
    super.dispose();
  }

  void _look() {
    final order = ref.read(orderProvider(widget.id)).asData?.value;
    if (!_awake || !mounted || order == null) return;
    if (order.s('paidAt').isEmpty) return;
    if (_told && order.i('unread') == 0) return;
    _told = true;
    ref.read(ordersRepositoryProvider).seen(widget.id).ignore();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
