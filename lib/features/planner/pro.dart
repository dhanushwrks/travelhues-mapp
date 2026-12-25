import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/private_box.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import 'planner_repository.dart';

/// Travelhues Pro as the server tells it. The server decides what it opens;
/// the app only shows it.
class ProView {
  const ProView({
    this.active = false,
    this.endsAt = '',
    this.price = 299,
    this.onSale = false,
    this.waiting = false,
    this.allowed = const {},
  });
  final bool active;
  final String endsAt;

  /// Rupees a month.
  final int price;
  final bool onSale;

  /// Asked to hear when it opens.
  final bool waiting;
  final Set<String> allowed;

  bool get noAds => allowed.contains('noAds');

  factory ProView.fromJson(Map<String, dynamic> m) => ProView(
    active: m['active'] == true,
    endsAt: m['endsAt'] is String ? m['endsAt'] as String : '',
    price: m['priceInr'] is int ? m['priceInr'] as int : 299,
    onSale: m['onSale'] == true,
    waiting: m['waiting'] == true,
    allowed: {
      for (final f in m['features'] as List? ?? const [])
        if (f is Map && f['allowed'] == true) '${f['key']}',
    },
  );
}

final proProvider = AsyncNotifierProvider<ProController, ProView>(
  ProController.new,
  retry: (_, _) => null,
);

class ProController extends AsyncNotifier<ProView> {
  @override
  Future<ProView> build() async {
    final repo = ref.watch(plannerRepositoryProvider);
    if (await ref.watch(sessionProvider.future) == null) return const ProView();
    return repo.pro();
  }

  Future<void> wait() async {
    final next = await ref.read(plannerRepositoryProvider).waitForPro();
    if (ref.mounted) state = AsyncData(next);
  }
}

/// What Pro gives, next to what everybody has. Only what works today.
const _benefits = [
  (
    icon: Icons.auto_awesome_rounded,
    title: 'Plans that learn from creators',
    pro: 'Niya looks at real days creators planned there, and thanks them by name.',
    free: 'Free: plans from your answers',
  ),
  (
    icon: Icons.forum_rounded,
    title: 'Twice the questions to Niya',
    pro: 'More room to change a plan and ask about it, every day.',
    free: 'Free: a set number each day',
  ),
  (
    icon: Icons.play_circle_rounded,
    title: 'No ads between videos',
    pro: 'Watch creators’ videos one after the other.',
    free: 'Free: one ad after three videos',
  ),
];

/// Asks no more than once a week by itself. What somebody taps always opens.
const _again = Duration(days: 7);
const _askedFile = 'pro-asked';

/// Offers Pro at a moment it would help. Nothing when they have it, wait for
/// it, or were asked lately.
Future<void> offerPro(
  BuildContext context,
  WidgetRef ref, {
  required String why,
}) async {
  final box = ref.read(privateBoxProvider);
  // Without somebody listening it may never finish.
  final held = ref.listenManual(proProvider, (_, _) {});
  try {
    final pro = await ref
        .read(proProvider.future)
        .timeout(const Duration(seconds: 2));
    if (pro.active || pro.waiting) return;
    final last = await box.readJson(_askedFile);
    final at = last is Map ? DateTime.tryParse('${last['at']}') : null;
    if (at != null && DateTime.now().difference(at) < _again) return;
    await box.writeJson(_askedFile, {'at': DateTime.now().toIso8601String()});
  } catch (_) {
    // Not worth making anybody wait for.
    return;
  } finally {
    held.close();
  }
  if (context.mounted) await showProSheet(context, why: why);
}

/// What Pro is, and why it is shown now.
Future<void> showProSheet(BuildContext context, {String why = ''}) =>
    showHueSheet<void>(
      context,
      title: 'Travelhues Pro',
      sub: why,
      builder: (_, _) => const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [ProBenefits(), SizedBox(height: 16), ProPrice()],
      ),
      footer: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ProButton(),
          TextButton(
            onPressed: () => Navigator.of(sheet).pop(),
            style: TextButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              foregroundColor: Hue.ink2,
            ),
            child: Text(
              'Not now',
              style: Hue.body(15, weight: FontWeight.w600, color: Hue.ink2),
            ),
          ),
        ],
      ),
    );

class ProBenefits extends StatelessWidget {
  const ProBenefits({super.key});

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
    child: Column(
      children: [
        for (final (i, b) in _benefits.indexed)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              border: i == 0 ? null : Border(top: BorderSide(color: Hue.hair)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Hue.brandSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(b.icon, size: 22, color: Hue.link),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        b.title,
                        style: Hue.body(15, weight: FontWeight.w700),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        b.pro,
                        style: Hue.body(14, color: Hue.ink2, height: 1.4),
                      ),
                      const SizedBox(height: 4),
                      Text(b.free, style: Hue.body(12, color: Hue.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class ProPrice extends ConsumerWidget {
  const ProPrice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pro = ref.watch(proProvider).asData?.value ?? const ProView();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            text: formatInr(pro.price),
            style: Hue.display(26),
            children: [
              TextSpan(
                text: ' a month',
                style: Hue.body(15, color: Hue.muted),
              ),
            ],
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),
        Text(
          pro.active
              ? 'You have Pro.'
              : 'Opening soon. You cannot be charged yet.',
          textAlign: TextAlign.center,
          style: Hue.body(13, color: Hue.muted, height: 1.4),
        ),
      ],
    );
  }
}

/// "Tell me when it opens", until it can be bought.
class ProButton extends ConsumerStatefulWidget {
  const ProButton({super.key});

  @override
  ConsumerState<ProButton> createState() => _ProButtonState();
}

class _ProButtonState extends ConsumerState<ProButton> {
  bool _busy = false;
  String _error = '';

  Future<void> _wait() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await ref.read(proProvider.notifier).wait();
    } catch (e) {
      _error = hueError(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final pro = ref.watch(proProvider).asData?.value ?? const ProView();
    if (pro.active) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_error, style: Hue.body(13, color: Hue.warn)),
          ),
        HueButton(
          pro.waiting ? 'You are on the list' : 'Tell me when it opens',
          icon: pro.waiting
              ? Icons.check_rounded
              : Icons.notifications_active_outlined,
          busy: _busy,
          onPressed: pro.waiting || _busy ? null : _wait,
        ),
      ],
    );
  }
}

/// `/pro`: the plan, its price and what stays free.
class ProScreen extends ConsumerWidget {
  const ProScreen({super.key});

  static const _free = [
    'Planning, sharing and saving as many trips as you want',
    'Saving a trip for offline, with its tickets',
    'Visa rules, emergency numbers and reminders',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pro = ref.watch(proProvider).asData?.value ?? const ProView();
    return HuePage(
      back: true,
      title: 'Travelhues Pro',
      sub: pro.active
          ? 'You have it. Thank you.'
          : 'For people who plan a lot, or want the best plan the first time.',
      gap: 28,
      footer: pro.active ? null : const ProButton(),
      children: [
        const ProBenefits(),
        const ProPrice(),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const HueSectionHeader('Always free'),
            const SizedBox(height: 12),
            HueCard(
              child: Column(
                children: [
                  for (final (i, f) in _free.indexed) ...[
                    if (i > 0) const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.check_rounded, size: 20, color: Hue.green),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(f, style: Hue.body(14, height: 1.4)),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        Text(
          'Creators’ calls, answers and itineraries are bought from them one by one. They are not part of Pro.',
          style: Hue.body(13, color: Hue.muted, height: 1.45),
        ),
      ],
    );
  }
}

/// One quiet line that leads to Pro, inside something else.
class ProLine extends ConsumerWidget {
  const ProLine({super.key, required this.text, required this.why});
  final String text;

  /// Said on top of the sheet.
  final String why;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pro = ref.watch(proProvider).asData?.value;
    if (pro == null || pro.active) return const SizedBox.shrink();
    return HueCard(
      color: Hue.brandSoft,
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      onTap: () => showProSheet(context, why: why),
      child: Row(
        children: [
          Icon(Icons.workspace_premium_rounded, color: Hue.link),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: Hue.body(14, weight: FontWeight.w600, height: 1.35),
            ),
          ),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right_rounded, color: Hue.link),
        ],
      ),
    );
  }
}

/// For a button that opens the page.
void openPro(BuildContext context) => context.push('/pro');
