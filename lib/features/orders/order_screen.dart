import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import '../creator_studio/service_forms.dart';
import '../creator_studio/studio_api.dart';
import 'order_files.dart';
import 'order_labels.dart';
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
  final _reply = TextEditingController();
  bool _busy = false;

  OrdersRepository get _repo => ref.read(ordersRepositoryProvider);

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  void _refresh() {
    ref.invalidate(orderProvider(widget.id));
    ref.invalidate(orderMessagesProvider(widget.id));
    ref.invalidate(myOrdersProvider);
    ref.invalidate(studioInboxProvider);
    ref.invalidate(studioSummaryProvider);
    ref.invalidate(studioEarningsProvider);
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

  Future<void> _send() async {
    final text = _reply.text.trim();
    if (text.isEmpty) return;
    if (await _do(() => _repo.send(widget.id, text))) _reply.clear();
  }

  @override
  Widget build(BuildContext context) {
    final order = ref.watch(orderProvider(widget.id));
    final o = order.asData?.value;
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
    final other = o.m(creator ? 'buyer' : 'creator');
    final status = o.s('status');
    final canWrite = const {
      'paid',
      'in_progress',
      'delivered',
      'completed',
    }.contains(status);
    return HuePage(
      back: true,
      title: other.s('displayName').isEmpty
          ? (creator ? 'Traveller' : 'Creator')
          : other.s('displayName'),
      sub: '${serviceName(o.s('kind'))} · ${statusLabel(o)}',
      onRefresh: () async => _refresh(),
      footer: canWrite ? _composer(o, creator) : null,
      children: [
        if (isOpenOrder(o)) _next(o, creator),
        if (!creator && filesAsked(o))
          SendFilesCard(order: o, onSent: _refresh),
        _summary(o, creator),
        if (canAskForFiles(o))
          AskFilesCard(order: o, onAsk: () => _askFiles(o)),
        if (o.s('kind') == 'call') _call(o, creator),
        // The yes or no comes before the talk.
        if (isWaitingOrder(o)) ..._actions(o, creator),
        if (canWrite) _messages(o),
        if (!isWaitingOrder(o)) ..._actions(o, creator),
      ],
    );
  }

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
          for (final (l, v) in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(l, style: Hue.body(13, color: Hue.muted)),
                  ),
                  Flexible(
                    child: Text(
                      v,
                      textAlign: TextAlign.right,
                      style: Hue.body(13, weight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          if (refunded) ...[
            const SizedBox(height: 8),
            Text(switch (o.s('refundReason')) {
              'missed_deadline' => 'Refunded in full: the deadline passed.',
              'not_accepted' =>
                'Refunded in full: it was not accepted in time.',
              _ when creator => 'You declined, so it was refunded in full.',
              _ => 'The creator could not take this. Refunded in full.',
            }, style: Hue.body(13, color: Hue.rust)),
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

  Widget _messages(Json o) {
    final messages = ref.watch(orderMessagesProvider(widget.id));
    final me = o.m(o.s('role') == 'creator' ? 'creator' : 'buyer').s('id');
    return messages.when(
      loading: () => const HueLoading(height: 80),
      error: (e, _) => HueError(error: e, onRetry: _refresh),
      data: (list) => Column(
        children: [
          for (final m in list)
            Align(
              alignment: m.s('senderId') == me
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                constraints: const BoxConstraints(maxWidth: 290),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: m.s('senderId') == me ? Hue.panel : Hue.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (m.s('body').isNotEmpty)
                      Text(
                        m.s('body'),
                        style: Hue.body(
                          14,
                          height: 1.4,
                          color: m.s('senderId') == me ? Colors.white : Hue.ink,
                        ),
                      ),
                    for (final f in m.l('attachments'))
                      if (f.s('id').isNotEmpty)
                        OrderFileTile(
                          orderId: widget.id,
                          file: f,
                          color: m.s('senderId') == me ? Colors.white : Hue.ink,
                          onRemove: m.s('senderId') == me && !_busy
                              ? () => _removeFile(f)
                              : null,
                        ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _composer(Json o, bool creator) {
    final answers = creator && o.s('kind') == 'dm' && isOpenOrder(o);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            key: const ValueKey('order-reply'),
            controller: _reply,
            minLines: 1,
            maxLines: 5,
            maxLength: 4000,
            textCapitalization: TextCapitalization.sentences,
            style: Hue.body(14),
            decoration: hueInput(answers ? 'Write your answer' : 'Message'),
          ),
        ),
        const SizedBox(width: 8),
        HueRoundButton(
          icon: Icons.arrow_upward_rounded,
          label: 'Send',
          dark: true,
          onTap: _busy ? () {} : _send,
        ),
      ],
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
