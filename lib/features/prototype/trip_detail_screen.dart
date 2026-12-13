import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/mock/prototype_controller.dart';
import '../../data/mock/prototype_models.dart';

/// The prototype trip: cost card, any number of day chips, a timeline,
/// per-card assist, and an ask bar. Edits stay in local state.
class PrototypeTripDetailScreen extends ConsumerStatefulWidget {
  const PrototypeTripDetailScreen({super.key});

  @override
  ConsumerState<PrototypeTripDetailScreen> createState() => _PrototypeTripDetailScreenState();
}

class _PrototypeTripDetailScreenState extends ConsumerState<PrototypeTripDetailScreen> {
  var _day = 0;
  var _details = false;
  final _ask = TextEditingController();

  @override
  void dispose() {
    _ask.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(prototypeControllerProvider);
    final days = state.days;
    final index = _day.clamp(0, days.length - 1);
    final day = days[index];
    final cost = summarizeTrip(days);
    final over = cost.total - state.budgetInr;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Japan trip'),
        actions: [
          if (state.undo.isNotEmpty)
            TextButton(
              onPressed: () => ref.read(prototypeControllerProvider.notifier).undo(),
              child: const Text('Undo'),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              children: [
                const Text('12–20 Mar · 2 travellers · sample data', style: TextStyle(color: ThColors.muted)),
                if (state.notice.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(state.notice, style: const TextStyle(color: ThColors.success, fontWeight: FontWeight.w600)),
                ],
                const SizedBox(height: 12),
                _CostCard(
                  cost: cost,
                  budget: state.budgetInr,
                  over: over,
                  open: _details,
                  onToggle: () => setState(() => _details = !_details),
                ),
                if (visaNeeded(state.passport)) ...[
                  const SizedBox(height: 10),
                  _VisaBanner(
                    line: visaLine(state.passport),
                    onTap: () => _open('https://www.mofa.go.jp/j_info/visit/visa/index.html'),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  key: const Key('day-chips'),
                  height: 64,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: days.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final selected = i == index;
                      return Material(
                        color: selected ? ThColors.primary : ThColors.card,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: () => setState(() => _day = i),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 74, minHeight: ThSpace.minTarget),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: selected ? ThColors.primary : ThColors.border),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text('Day ${i + 1}', style: TextStyle(fontWeight: FontWeight.w700, color: selected ? ThColors.white : ThColors.foreground)),
                                Text(days[i].date.split(' ').skip(1).join(' '), style: TextStyle(fontSize: 12, color: selected ? ThColors.white : ThColors.muted)),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
                Text('Day ${index + 1} · ${day.title}', style: Theme.of(context).textTheme.titleLarge),
                Text('${day.date} · ${day.city} · ${day.items.length} stops', style: const TextStyle(color: ThColors.muted)),
                const SizedBox(height: 8),
                for (final item in day.items) _ItemCard(item: item, onAssist: () => _assist(item.title)),
              ],
            ),
          ),
          Material(
            color: ThColors.card,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ask,
                        decoration: const InputDecoration(hintText: 'Ask for changes or questions…'),
                        textInputAction: TextInputAction.send,
                        onSubmitted: _assist,
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Ask',
                      onPressed: () => _assist(_ask.text),
                      icon: const Icon(Icons.send_rounded, color: ThColors.primaryText),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _assist(String query) async {
    final text = query.trim().isEmpty ? 'relax the day' : query.trim();
    _ask.clear();
    final days = ref.read(prototypeControllerProvider).days;
    final proposals = proposalsFor(text, days);
    if (!mounted || proposals.isEmpty) return;
    final chosen = await showModalBottomSheet<AssistantProposal>(
      context: context,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Plan assistant', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            const SizedBox(height: 6),
            Text('About: $text', style: const TextStyle(color: ThColors.muted)),
            const SizedBox(height: 12),
            for (final proposal in proposals) ...[
              Text(proposal.title, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(proposal.before, style: const TextStyle(color: ThColors.muted, fontSize: 13)),
              Text(proposal.after),
              const SizedBox(height: 8),
              FilledButton(onPressed: () => Navigator.pop(context, proposal), child: const Text('Approve')),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Not now'),
              ),
            ],
          ],
        ),
      ),
    );
    if (chosen != null) ref.read(prototypeControllerProvider.notifier).apply(chosen);
  }

  Future<void> _open(String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }
}

class _CostCard extends StatelessWidget {
  const _CostCard({
    required this.cost,
    required this.budget,
    required this.over,
    required this.open,
    required this.onToggle,
  });

  final TripCost cost;
  final int budget;
  final int over;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ThColors.card,
        borderRadius: BorderRadius.circular(ThRadius.md),
        border: Border.all(color: ThColors.hair),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Approx. trip cost', style: TextStyle(color: ThColors.muted, fontSize: 12, fontWeight: FontWeight.w600)),
          Text(formatInr(cost.total), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          Text(
            over > 0 ? '${formatInr(over)} over the ${formatInr(budget)} budget' : '${formatInr(budget - cost.total)} left of ${formatInr(budget)}',
            style: TextStyle(color: over > 0 ? ThColors.error : ThColors.muted),
          ),
          const SizedBox(height: 8),
          for (final entry in cost.byCategory.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(child: Text(entry.key)),
                  Text(formatInr(entry.value), style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          TextButton(
            onPressed: onToggle,
            child: Text(open ? 'Hide details' : 'View details'),
          ),
          if (open)
            for (final item in cost.top)
              Row(
                children: [
                  Expanded(child: Text(item.title, style: const TextStyle(fontSize: 13))),
                  Text(formatInr(item.price ?? 0), style: const TextStyle(fontSize: 13)),
                ],
              ),
        ],
      ),
    );
  }
}

class _VisaBanner extends StatelessWidget {
  const _VisaBanner({required this.line, required this.onTap});

  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ThColors.warningBackground,
      borderRadius: BorderRadius.circular(ThRadius.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ThRadius.md),
        child: Container(
          constraints: const BoxConstraints(minHeight: ThSpace.minTarget),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(ThRadius.md),
            border: Border.all(color: ThColors.warning),
          ),
          child: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: ThColors.warning),
              const SizedBox(width: 8),
              Expanded(child: Text(line, style: const TextStyle(fontWeight: FontWeight.w700))),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item, required this.onAssist});

  final MockItem item;
  final VoidCallback onAssist;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: item.tag == 'Assistant' ? ThColors.highlight : ThColors.card,
        borderRadius: BorderRadius.circular(ThRadius.md),
        border: Border.all(color: item.tag == 'Assistant' ? ThColors.primary : ThColors.hair),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(item.kindLabel, style: const TextStyle(color: ThColors.muted, fontSize: 12, fontWeight: FontWeight.w700))),
              IconButton(
                tooltip: 'Ask about ${item.title}',
                onPressed: onAssist,
                icon: const Icon(Icons.auto_awesome_rounded, color: ThColors.primaryText),
              ),
            ],
          ),
          Text('${item.time}  ${item.title}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          if (item.subtitle.isNotEmpty) Text(item.subtitle, style: const TextStyle(color: ThColors.muted)),
          if (item.tip.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Tip: ${item.tip}')),
          const SizedBox(height: 6),
          Text(
            item.price == null ? 'Price not set' : item.price == 0 ? 'Free' : '${formatInr(item.price!)} · 2 adults',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (item.kind == MockKind.activity) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                _Partner(label: 'Book on Headout', url: 'https://www.headout.com'),
                _Partner(label: 'GetYourGuide', url: 'https://www.getyourguide.com'),
              ],
            ),
          ],
          if (item.kind == MockKind.stay) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                _Partner(label: 'Booking.com', url: 'https://www.booking.com'),
                _Partner(label: 'Airbnb', url: 'https://www.airbnb.com'),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Partner extends StatelessWidget {
  const _Partner({required this.label, required this.url});

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
      child: Text(label),
    );
  }
}
