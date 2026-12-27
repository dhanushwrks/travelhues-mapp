import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../creator_studio/service_forms.dart';
import '../creator_studio/studio_api.dart';
import 'order_labels.dart';
import 'orders_repository.dart';

/// Books one of a creator's services: a question, a call slot or a trip brief,
/// then payment.
Future<void> showBookSheet(
  BuildContext context,
  WidgetRef ref, {
  required String username,
  required String name,
  required Json service,
  required bool paymentsOpen,
}) async {
  if (ref.read(sessionProvider).value == null) {
    context.push('/login/user?next=${Uri.encodeComponent('/u/$username')}');
    return;
  }
  final kind = service.s('kind');
  final orderId = await showHueSheet<String>(
    context,
    title: serviceName(kind),
    sub: 'with $name',
    builder: (_, _) => _BookForm(
      username: username,
      name: name.split(' ').first,
      service: service,
      paymentsOpen: paymentsOpen,
    ),
  );
  if (orderId != null && context.mounted) context.push('/orders/$orderId');
}

class _BookForm extends ConsumerStatefulWidget {
  const _BookForm({
    required this.username,
    required this.name,
    required this.service,
    required this.paymentsOpen,
  });
  final String username;
  final String name;
  final Json service;
  final bool paymentsOpen;

  @override
  ConsumerState<_BookForm> createState() => _BookFormState();
}

class _BookFormState extends ConsumerState<_BookForm> {
  final _text = TextEditingController();
  final _where = TextEditingController();
  int _days = 5;
  int _people = 2;
  String _date = '';
  String _slot = '';
  bool _busy = false;

  String get kind => widget.service.s('kind');

  @override
  void dispose() {
    _text.dispose();
    _where.dispose();
    super.dispose();
  }

  bool get _ready => switch (kind) {
    'dm' => _text.text.trim().isNotEmpty,
    'call' => _slot.isNotEmpty,
    'custom_plan' => _where.text.trim().isNotEmpty,
    _ => _text.text.trim().isNotEmpty,
  };

  Json get _details => switch (kind) {
    'dm' => {'question': _text.text.trim()},
    'call' => {'startsAt': _slot, 'topic': _text.text.trim()},
    _ => {
      'note': _text.text.trim(),
      if (kind == 'custom_plan')
        'brief': {
          'destination': _where.text.trim(),
          'days': _days,
          'travellers': _people,
        },
    },
  };

  Future<void> _book() async {
    setState(() => _busy = true);
    final repo = ref.read(ordersRepositoryProvider);
    try {
      final order = await repo.create(kind, widget.username, _details);
      final id = order.s('id');
      // The order page offers to pay again if this step fails.
      await repo.payTest(id).catchError((_) {});
      ref.invalidate(myOrdersProvider);
      ref.invalidate(callSlotsProvider);
      if (mounted) Navigator.of(context).pop(id);
    } catch (e) {
      ref.invalidate(callSlotsProvider);
      if (mounted) {
        setState(() {
          _busy = false;
          _slot = '';
        });
        hueToast(context, hueError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.service;
    final price = formatInr(s.d('priceInr'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Before they write, not after.
        if (!widget.paymentsOpen) ...[
          HueCard(
            color: Hue.blush,
            child: Text(
              'Booking opens soon. We are still setting up payments.',
              style: Hue.body(13, height: 1.4),
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (s.s('description').isNotEmpty) ...[
          Text(s.s('description'), style: Hue.body(14)),
          const SizedBox(height: 14),
        ],
        if (kind == 'call') ..._slots(),
        if (kind == 'custom_plan') ...[
          TextField(
            controller: _where,
            maxLength: 120,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
            style: Hue.body(15),
            decoration: hueInput('Krabi and Koh Lanta', label: 'Where to'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: Text('Days', style: Hue.body(14))),
              HueCounter(
                text: '$_days',
                lessLabel: 'Fewer days',
                moreLabel: 'More days',
                onLess: _days <= 1 ? null : () => setState(() => _days--),
                onMore: _days >= 30 ? null : () => setState(() => _days++),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: Text('Travellers', style: Hue.body(14))),
              HueCounter(
                text: '$_people',
                lessLabel: 'Fewer travellers',
                moreLabel: 'More travellers',
                onLess: _people <= 1 ? null : () => setState(() => _people--),
                onMore: _people >= 20 ? null : () => setState(() => _people++),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          key: const ValueKey('book-text'),
          controller: _text,
          minLines: 3,
          maxLines: 6,
          maxLength: kind == 'call' ? 1000 : 2000,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          style: Hue.body(15),
          decoration: hueInput(switch (kind) {
            'dm' => 'Ask your question',
            'call' => 'What do you want to talk about? (optional)',
            'custom_plan' => 'Budget, pace, must-sees (optional)',
            _ => 'Paste your plan, or say what to check',
          }),
        ),
        const SizedBox(height: 12),
        Text(switch (kind) {
          'dm' =>
            'It goes straight to ${widget.name}. You get an answer ${withinLabel(s.i('slaHours'))}, or all your money back.',
          'call' =>
            '${widget.name} has to accept first, ${acceptLabel(s)}. We hold this time for you. If they do not accept, you get all your money back.',
          _ =>
            '${widget.name} has to accept first, ${acceptLabel(s)}. Then you get it ${withinLabel(s.i('slaHours'))}. If not, you get all your money back.',
        }, style: Hue.body(12, color: Hue.muted)),
        const SizedBox(height: 14),
        if (widget.paymentsOpen) ...[
          HueButton(
            'Pay $price',
            busy: _busy,
            onPressed: _ready ? _book : null,
          ),
          const SizedBox(height: 8),
          Text(
            'Test payment. No money is taken.',
            textAlign: TextAlign.center,
            style: Hue.body(12, color: Hue.muted),
          ),
        ] else
          HueButton('Pay $price', onPressed: null),
      ],
    );
  }

  List<Widget> _slots() {
    final slots = ref.watch(callSlotsProvider(widget.username));
    return [
      slots.when(
        loading: () => const HueLoading(height: 120),
        error: (e, _) => HueError(
          error: e,
          onRetry: () => ref.invalidate(callSlotsProvider),
        ),
        data: (list) {
          final byDay = <String, List<(String, DateTime)>>{};
          for (final s in list) {
            final at = DateTime.tryParse(s.s('startsAt'))?.toLocal();
            if (at != null) {
              (byDay[dayLabel(at)] ??= []).add((s.s('startsAt'), at));
            }
          }
          if (byDay.isEmpty) {
            return Text(
              'No free times in the next few weeks. Try a Priority DM.',
              style: Hue.body(14, color: Hue.muted),
            );
          }
          final day = byDay.containsKey(_date) ? _date : byDay.keys.first;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final d in byDay.keys)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: HueChip(
                          d,
                          selected: d == day,
                          onTap: () => setState(() {
                            _date = d;
                            _slot = '';
                          }),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (iso, at) in byDay[day]!)
                    HueChip(
                      timeLabel(at),
                      selected: iso == _slot,
                      onTap: () => setState(() => _slot = iso),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text('Your local time', style: Hue.body(12, color: Hue.muted)),
            ],
          );
        },
      ),
      const SizedBox(height: 14),
    ];
  }
}
