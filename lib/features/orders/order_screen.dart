import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import '../account/account_kit.dart';
import '../creator_studio/service_forms.dart';
import '../creator_studio/studio_api.dart';
import 'chat.dart';
import 'order_files.dart';
import 'order_labels.dart';
import 'order_live.dart';
import 'orders_repository.dart';

/// `/orders/:id`: one booking, seen by the traveler or the creator. The API
/// says which side the viewer is on.
class OrderScreen extends ConsumerStatefulWidget {
  const OrderScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends ConsumerState<OrderScreen> {
  bool _busy = false;

  OrdersRepository get _repo => ref.read(ordersRepositoryProvider);

  void _refresh() {
    ref.invalidate(orderProvider(widget.id));
    ref.invalidate(orderMessagesProvider(widget.id));
    ref.invalidate(myOrdersProvider);
    ref.invalidate(creatorOrdersProvider);
    ref.invalidate(studioSummaryProvider);
    ref.invalidate(studioEarningsProvider);
    ref.invalidate(creatorMoneyProvider);
  }

  Future<bool> _do(Future<void> Function() work, [String done = '']) async {
    setState(() => _busy = true);
    try {
      await work();
      _refresh();
      if (mounted && done.isNotEmpty) hueToast(context, done);
      return true;
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // What the other one does shows up while this is open.
    ref.watch(orderLiveProvider);
    final order = ref.watch(orderProvider(widget.id));
    final o = order.value;
    if (o == null) {
      return HuePage(
        back: true,
        title: 'Booking',
        children: [
          order.hasError
              ? HueError(error: order.error!, onRetry: _refresh)
              : const HueLoading(height: 260),
        ],
      );
    }
    final creator = o.s('role') == 'creator';
    final status = o.s('status');
    final paid = !const {
      'pending_payment',
      'cancelled',
      'expired',
    }.contains(status);
    final canWrite = paid && status != 'refunded';
    if (o.s('kind') == 'dm' && paid) {
      return ReadsOrder(id: widget.id, child: _chat(o, creator, canWrite));
    }
    return ReadsOrder(
      id: widget.id,
      child: HuePage(
        back: true,
        title: _name(o),
        sub: '${serviceName(o.s('kind'))} · ${statusLabel(o)}',
        onRefresh: () async => _refresh(),
        footer: canWrite
            ? ChatComposer(orderId: widget.id, hint: 'Message')
            : null,
        children: [
          if (isOpenOrder(o)) _next(o, creator),
          _summary(o, creator),
          if (o.s('kind') == 'call') _call(o, creator),
          // The yes or no comes before the talk.
          if (isWaitingOrder(o)) ..._actions(o, creator),
          if (canWrite) _thread(o, scrolls: false),
          if (!isWaitingOrder(o)) ..._actions(o, creator),
        ],
      ),
    );
  }

  String _name(Json o) {
    final creator = o.s('role') == 'creator';
    final name = o.m(creator ? 'buyer' : 'creator').s('displayName');
    return name.isNotEmpty
        ? name
        : creator
        ? 'Traveller'
        : 'Creator';
  }

  // ── A Priority DM is a conversation ──────────────────────────────────────

  Widget _chat(Json o, bool creator, bool canWrite) => Scaffold(
    backgroundColor: Hue.ground,
    body: SafeArea(
      bottom: false,
      child: Column(
        children: [
          _ChatHead(order: o, name: _name(o), onMore: () => _more(o, creator)),
          _strip(o, creator),
          Expanded(child: _thread(o)),
          if (canWrite)
            Container(
              padding: EdgeInsets.fromLTRB(
                creator && canAskForFiles(o) ? 8 : 16,
                10,
                14,
                10 + MediaQuery.paddingOf(context).bottom,
              ),
              decoration: BoxDecoration(
                color: Hue.ground,
                border: Border(top: BorderSide(color: Hue.hair)),
              ),
              child: ChatComposer(
                orderId: widget.id,
                hint: creator && isOpenOrder(o)
                    ? 'Write your answer'
                    : 'Message',
                onAsk: canAskForFiles(o) ? () => _askFiles(o) : null,
              ),
            ),
        ],
      ),
    ),
  );

  /// Under the name: what is waited for, by whom and how long.
  Widget _strip(Json o, bool creator) {
    final them = _name(o).split(' ').first;
    final due = orderTime(o, 'dueAt');
    if (isOpenOrder(o) && due != null) {
      return creator
          ? _Ticking(
              builder: (now) {
                final left = leftLabel(due, now);
                return _Strip(
                  icon: Icons.timer_outlined,
                  strong: isSoon(due, now),
                  title: left.isEmpty ? 'Time is up' : 'Answer in $left',
                  text:
                      'Your first message is your answer, and you get ${formatInr(o.d('youGetInr'))}. Too late, and $them is refunded.',
                );
              },
            )
          : _Strip(
              icon: Icons.check_circle_outline_rounded,
              title: '$them has your message',
              text:
                  'You get an answer by ${momentLabel(o.s('dueAt'))}, or all your money back.',
            );
    }
    if (o.s('status') == 'refunded') {
      return _Strip(
        icon: Icons.undo_rounded,
        strong: true,
        title: 'Refunded in full',
        text: _refundWhy(o, creator),
      );
    }
    if (!creator && o.s('status') == 'delivered') {
      return _Strip(
        icon: Icons.mark_chat_read_outlined,
        title: '$them answered',
        text: 'Got what you needed?',
        action: 'All good',
        onAction: _busy
            ? null
            : () => _do(() => _repo.complete(widget.id), 'Thanks'),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _thread(Json o, {bool scrolls = true}) {
    final messages = ref.watch(orderMessagesProvider(widget.id));
    final list = messages.value;
    if (list == null) {
      return Padding(
        padding: scrolls ? const EdgeInsets.all(16) : EdgeInsets.zero,
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: scrolls ? null : 1,
          child: messages.hasError
              ? HueError(error: messages.error!, onRetry: _refresh)
              : const HueLoading(height: 80),
        ),
      );
    }
    return ChatThread(
      order: o,
      messages: list,
      withQuestion: scrolls,
      scrolls: scrolls,
      onRemoveFile: _busy ? null : _removeFile,
      below: [
        if (o.s('role') != 'creator' && filesAsked(o))
          Padding(
            key: const ValueKey('send-files'),
            padding: const EdgeInsets.only(top: 14),
            child: SendFilesCard(order: o, onSent: _refresh),
          ),
      ],
    );
  }

  /// Everything that is not talking: what it cost, and ways out.
  Future<void> _more(Json o, bool creator) async {
    final other = o.m(creator ? 'buyer' : 'creator');
    final pick = await showHueSheet<String>(
      context,
      title: 'Priority DM',
      sub: '${creator ? 'From' : 'To'} ${_name(o)}',
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (label, value) in [
            ('Status', statusLabel(o)),
            if (creator)
              ('You get', formatInr(o.d('youGetInr')))
            else
              ('Price', formatInr(o.d('amountInr'))),
            ('Sent', momentLabel(o.s('paidAt'))),
            if (isOpenOrder(o)) ('Answer by', momentLabel(o.s('dueAt'))),
            if (o.s('deliveredAt').isNotEmpty)
              ('Answered', momentLabel(o.s('deliveredAt'))),
          ])
            if (value.isNotEmpty) _Line(label, value),
          const SizedBox(height: 12),
          HueGroup(
            children: [
              if (creator && canAskForFiles(o))
                HueRow(
                  icon: Icons.attach_file_rounded,
                  title: 'Ask for files',
                  sub: 'A booking, a map or a picture',
                  onTap: () => Navigator.pop(context, 'files'),
                ),
              if (!creator && other.s('username').isNotEmpty)
                HueRow(
                  icon: Icons.person_outline_rounded,
                  title: 'See ${_name(o).split(' ').first}\'s page',
                  onTap: () => Navigator.pop(context, 'page'),
                ),
              if (!creator && o.s('status') == 'delivered')
                HueRow(
                  icon: Icons.done_all_rounded,
                  title: 'All good, close this',
                  onTap: () => Navigator.pop(context, 'close'),
                ),
              if (creator && isOpenOrder(o))
                HueRow(
                  icon: Icons.undo_rounded,
                  title: 'Decline and refund',
                  warn: true,
                  onTap: () => Navigator.pop(context, 'decline'),
                ),
              HueRow(
                icon: Icons.help_outline_rounded,
                title: 'Get help',
                onTap: () => Navigator.pop(context, 'help'),
              ),
            ],
          ),
        ],
      ),
    );
    if (!mounted) return;
    switch (pick) {
      case 'files':
        await _askFiles(o);
      case 'page':
        await context.push('/u/${other.s('username')}');
      case 'close':
        await _do(() => _repo.complete(widget.id), 'Thanks');
      case 'decline':
        await _decline();
      case 'help':
        await context.push('/help');
    }
  }

  static String _refundWhy(Json o, bool creator) =>
      switch (o.s('refundReason')) {
        'missed_deadline' => 'The deadline passed.',
        'not_accepted' => 'It was not accepted in time.',
        _ when creator => 'You declined it.',
        _ => 'The creator could not take this.',
      };

  /// What happens now, and by when.
  Widget _next(Json o, bool creator) {
    final by = momentLabel(o.s('dueAt'));
    final name = o
        .m(creator ? 'buyer' : 'creator')
        .s('displayName')
        .split(' ')
        .first;
    final them = name.isEmpty
        ? (creator ? 'the traveller' : 'The creator')
        : name;
    final call = o.s('kind') == 'call';
    final dm = o.s('kind') == 'dm';
    final (icon, title, text) = isWaitingOrder(o)
        ? creator
              ? (
                  Icons.front_hand_outlined,
                  'Can you take this?',
                  'Accept by $by, or $them gets all the money back.',
                )
              : (
                  Icons.hourglass_top_rounded,
                  'Waiting for $them to accept',
                  'They have until $by. If they do not accept, you get all your money back.',
                )
        : creator
        ? (
            Icons.check_circle_outline_rounded,
            call ? 'You accepted this call' : 'It is your turn',
            call
                ? 'Add your meeting link before it starts.'
                : '${dm ? 'Answer' : 'Deliver'} by $by, or $them gets all the money back.',
          )
        : (
            Icons.check_circle_outline_rounded,
            dm ? '$them has your message' : '$them accepted',
            call
                ? 'Your call is booked.'
                : 'You get ${dm
                      ? 'an answer'
                      : o.s('kind') == 'custom_plan'
                      ? 'your trip'
                      : 'your review'} by $by, or all your money back.',
          );
    return HueCard(
      color: isWaitingOrder(o) ? Hue.blush : Hue.mint,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: Hue.ink),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Hue.body(16, weight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(text, style: Hue.body(13, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summary(Json o, bool creator) {
    final d = o.m('details');
    final brief = d.m('brief');
    final refunded = o.s('status') == 'refunded';
    final lines = [
      if (brief.s('destination').isNotEmpty) ('Where', brief.s('destination')),
      if (brief.i('days') > 0) ('Days', '${brief.i('days')}'),
      if (brief.i('travellers') > 0) ('Travellers', '${brief.i('travellers')}'),
      if (brief.s('budget').isNotEmpty) ('Budget', brief.s('budget')),
      if (creator)
        ('You get', formatInr(o.d('youGetInr')))
      else
        ('Price', formatInr(o.d('amountInr'))),
    ];
    final asked = [
      d.s('question'),
      d.s('topic'),
      d.s('note'),
    ].firstWhere((v) => v.isNotEmpty, orElse: () => '');
    return HueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (asked.isNotEmpty) ...[
            Text(creator ? 'THEY WROTE' : 'YOU WROTE', style: Hue.label()),
            const SizedBox(height: 4),
            SelectableText(asked, style: Hue.body(15, height: 1.45)),
            const SizedBox(height: 12),
          ],
          for (final (l, v) in lines) _Line(l, v),
          if (refunded) ...[
            const SizedBox(height: 8),
            Text(
              'Refunded in full. ${_refundWhy(o, creator)}',
              style: Hue.body(13, color: Hue.rust),
            ),
          ],
        ],
      ),
    );
  }

  Widget _call(Json o, bool creator) {
    final call = o.m('call');
    final link = call.s('meetingUrl');
    final waiting = isWaitingOrder(o);
    final booked = call.s('status') == 'booked' && !waiting;
    return HueCard(
      color: Hue.mint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            momentLabel(call.s('startsAt')),
            style: Hue.body(17, weight: FontWeight.w700, color: Hue.green),
          ),
          const SizedBox(height: 4),
          Text(
            waiting
                ? 'This time is held until ${creator ? 'you answer' : 'they answer'}.'
                : !booked
                ? 'This call is not on any more.'
                : link.isNotEmpty
                ? link
                : creator
                ? 'Add a Google Meet or Zoom link so they can join.'
                : 'The creator adds the meeting link before the call.',
            style: Hue.body(13, color: link.isEmpty ? Hue.ink : Hue.link),
          ),
          if (booked && link.isNotEmpty) ...[
            const SizedBox(height: 12),
            HueButton(
              'Join call',
              icon: Icons.videocam_rounded,
              onPressed: () => launchUrl(
                Uri.parse(link),
                mode: LaunchMode.externalApplication,
              ),
            ),
          ],
          if (booked && creator && isOpenOrder(o)) ...[
            const SizedBox(height: 10),
            HueButton(
              link.isEmpty ? 'Add meeting link' : 'Change link',
              secondary: true,
              onPressed: () => _meetingLink(link),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _actions(Json o, bool creator) {
    final kind = o.s('kind');
    final status = o.s('status');
    final open = isOpenOrder(o);
    final waiting = isWaitingOrder(o);
    final plan = kind == 'custom_plan' || kind == 'plan_review';
    final given = o.m('details').m('deliverable').s('tripId');
    final ended =
        DateTime.tryParse(o.m('call').s('endsAt'))?.isBefore(DateTime.now()) ??
        false;
    return [
      if (given.isNotEmpty)
        HueButton(
          creator ? 'See the trip you sent' : 'Open your trip',
          icon: Icons.route_rounded,
          onPressed: () => context.push('/t/$given'),
        ),
      if (creator && open) ...[
        if (waiting)
          HueButton(
            'Accept',
            busy: _busy,
            onPressed: () => _do(() => _repo.accept(widget.id), 'Accepted'),
          ),
        if (plan && !waiting)
          HueButton(
            kind == 'custom_plan' ? 'Send the trip' : 'Send your review',
            onPressed: () => _deliver(kind),
          ),
        if (kind == 'call' && ended && !waiting)
          HueButton(
            'The call happened',
            busy: _busy,
            onPressed: () => _do(() => _repo.deliver(widget.id), 'Marked done'),
          ),
        if (kind != 'call' || !ended)
          HueButton(
            kind == 'call' && !waiting
                ? 'Cancel and refund'
                : 'Decline and refund',
            secondary: true,
            onPressed: _decline,
          ),
      ],
      if (!creator && status == 'pending_payment') ...[
        HueButton(
          'Pay ${formatInr(o.d('amountInr'))}',
          busy: _busy,
          onPressed: () => _do(() => _repo.payTest(widget.id), 'Booked'),
        ),
        HueButton(
          'Cancel',
          secondary: true,
          onPressed: () => _do(() => _repo.cancel(widget.id)),
        ),
      ],
      if (!creator && status == 'delivered')
        HueButton(
          'All good, close this',
          secondary: true,
          onPressed: () => _do(() => _repo.complete(widget.id), 'Thanks'),
        ),
    ];
  }

  Future<void> _askFiles(Json o) async {
    final open = isOpenOrder(o);
    final note = await _ask(
      title: 'Ask for files',
      sub:
          'They can send 5 PDFs or pictures, up to 10 MB each. Never ask for passports, cards or passwords.'
          '${open ? ' This is not your answer yet: you still answer by ${momentLabel(o.s('dueAt'))}.' : ''}',
      hint: 'What do you need? Your hotel booking...',
      action: 'Ask',
    );
    if (note != null) {
      await _do(() => _repo.askForFiles(widget.id, note), 'Asked');
    }
  }

  Future<void> _removeFile(Json file) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this file?'),
        content: Text('${file.s('name')} is deleted for both of you.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _do(() => _repo.removeFile(widget.id, file.s('id')), 'Removed');
    }
  }

  Future<void> _meetingLink(String current) async {
    final url = await _ask(
      title: 'Meeting link',
      hint: 'https://meet.google.com/...',
      action: 'Save',
      initial: current,
      check: (v) => v.startsWith('https://') ? '' : 'Start with https://',
    );
    if (url != null) {
      await _do(() => _repo.meetingLink(widget.id, url), 'Link saved');
    }
  }

  Future<void> _decline() async {
    final reason = await _ask(
      title: 'Decline and refund?',
      sub: 'The traveller gets all their money back. This cannot be undone.',
      hint: 'Reason (optional)',
      action: 'Decline and refund',
    );
    if (reason != null) {
      await _do(() => _repo.decline(widget.id, reason), 'Refunded');
    }
  }

  Future<String?> _ask({
    required String title,
    String sub = '',
    required String hint,
    required String action,
    String initial = '',
    String Function(String)? check,
  }) => showHueSheet<String>(
    context,
    title: title,
    sub: sub,
    builder: (_, _) =>
        _AskForm(hint: hint, action: action, initial: initial, check: check),
  );

  Future<void> _deliver(String kind) async {
    final sent = await showHueSheet<({String trip, String note})>(
      context,
      title: kind == 'custom_plan' ? 'Send the trip' : 'Send your review',
      sub: kind == 'custom_plan'
          ? 'Pick the trip you built. A draft is seen only by this traveller.'
          : 'Write your notes. You can attach a trip too.',
      builder: (_, _) => _DeliverForm(needsTrip: kind == 'custom_plan'),
    );
    if (sent != null) {
      await _do(
        () => _repo.deliver(widget.id, tripId: sent.trip, message: sent.note),
        'Sent',
      );
    }
  }
}

/// Who it is, and what they are doing right now.
class _ChatHead extends ConsumerWidget {
  const _ChatHead({
    required this.order,
    required this.name,
    required this.onMore,
  });
  final Json order;
  final String name;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final other = order.m(order.s('role') == 'creator' ? 'buyer' : 'creator');
    final typing = ref.watch(orderTypingProvider(order.s('id')));
    final sub = typing ? 'Writing...' : 'Priority DM · ${statusLabel(order)}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        children: [
          HueRoundButton(
            icon: Icons.arrow_back_ios_new_rounded,
            label: 'Back',
            onTap: () => context.canPop() ? context.pop() : context.go('/'),
          ),
          const SizedBox(width: 12),
          HueAvatar(name: name, image: other.s('avatarUrl'), size: 42),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(17, weight: FontWeight.w700),
                ),
                HueSwap(
                  id: sub,
                  child: Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.body(
                      13,
                      weight: typing ? FontWeight.w600 : FontWeight.w400,
                      color: typing ? Hue.green : Hue.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          HueRoundButton(
            icon: Icons.more_horiz_rounded,
            label: 'Details and options',
            onTap: onMore,
          ),
        ],
      ),
    );
  }
}

class _Strip extends StatelessWidget {
  const _Strip({
    required this.icon,
    required this.title,
    required this.text,
    this.strong = false,
    this.action = '',
    this.onAction,
  });
  final IconData icon;
  final String title;
  final String text;
  final bool strong;
  final String action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Container(
    color: strong ? Hue.blush : Hue.mint,
    padding: const EdgeInsets.fromLTRB(20, 10, 16, 10),
    child: Row(
      children: [
        Icon(icon, size: 20, color: strong ? Hue.rust : Hue.green),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Hue.body(
                  14,
                  weight: FontWeight.w700,
                  color: strong ? Hue.rust : Hue.ink,
                ),
              ),
              Text(text, style: Hue.body(12, height: 1.35)),
            ],
          ),
        ),
        if (action.isNotEmpty)
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(64, 44),
              backgroundColor: Hue.white,
              foregroundColor: Hue.ink,
            ),
            onPressed: onAction,
            child: Text(
              action,
              style: Hue.body(13, weight: FontWeight.w700),
            ),
          ),
      ],
    ),
  );
}

/// Drawn again every half minute, for times that run down.
class _Ticking extends StatefulWidget {
  const _Ticking({required this.builder});
  final Widget Function(DateTime now) builder;

  @override
  State<_Ticking> createState() => _TickingState();
}

class _TickingState extends State<_Ticking> {
  late final _timer = Timer.periodic(
    const Duration(seconds: 30),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(DateTime.now());
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(child: Text(label, style: Hue.body(13, color: Hue.muted))),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: Hue.body(13, weight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

class _AskForm extends StatefulWidget {
  const _AskForm({
    required this.hint,
    required this.action,
    required this.initial,
    this.check,
  });
  final String hint;
  final String action;
  final String initial;
  final String Function(String)? check;

  @override
  State<_AskForm> createState() => _AskFormState();
}

class _AskFormState extends State<_AskForm> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _text,
        maxLength: 300,
        style: Hue.body(15),
        decoration: hueInput(widget.hint),
      ),
      const SizedBox(height: 14),
      HueButton(
        widget.action,
        onPressed: () {
          final value = _text.text.trim();
          final problem = widget.check?.call(value) ?? '';
          problem.isEmpty
              ? Navigator.of(context).pop(value)
              : hueToast(context, problem);
        },
      ),
    ],
  );
}

class _DeliverForm extends ConsumerStatefulWidget {
  const _DeliverForm({required this.needsTrip});
  final bool needsTrip;

  @override
  ConsumerState<_DeliverForm> createState() => _DeliverFormState();
}

class _DeliverFormState extends ConsumerState<_DeliverForm> {
  final _note = TextEditingController();
  String _trip = '';

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trips = ref.watch(studioTripsProvider);
    final list = trips.asData?.value ?? const <Json>[];
    final ready = widget.needsTrip
        ? _trip.isNotEmpty
        : _note.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (trips.isLoading) const HueLoading(height: 80),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in list)
              HueChip(
                t.s('status') == 'live'
                    ? t.s('title')
                    : '${t.s('title')} (draft)',
                selected: t.s('id') == _trip,
                onTap: () =>
                    setState(() => _trip = t.s('id') == _trip ? '' : t.s('id')),
              ),
          ],
        ),
        if (widget.needsTrip) ...[
          const SizedBox(height: 10),
          HueButton(
            'Build a new trip',
            secondary: true,
            icon: Icons.add_rounded,
            onPressed: () async {
              await context.push('/creator/build');
              ref.invalidate(studioTripsProvider);
            },
          ),
        ],
        const SizedBox(height: 14),
        TextField(
          controller: _note,
          minLines: 3,
          maxLines: 8,
          maxLength: 4000,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          style: Hue.body(15),
          decoration: hueInput(
            widget.needsTrip ? 'A note with it (optional)' : 'Your review',
          ),
        ),
        const SizedBox(height: 14),
        HueButton(
          'Send',
          onPressed: ready
              ? () =>
                    Navigator.of(context)
                        .pop((trip: _trip, note: _note.text.trim()))
              : null,
        ),
      ],
    );
  }
}
