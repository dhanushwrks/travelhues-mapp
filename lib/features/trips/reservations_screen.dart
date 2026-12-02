import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/widgets/motion.dart';
import '../studio/studio_kit.dart';
import 'trip_models.dart';
import 'trip_repository.dart';
import 'trip_widgets.dart';

IconData reservationIcon(ReservationKind kind) => switch (kind) {
      ReservationKind.flight => Icons.flight_takeoff_rounded,
      ReservationKind.stay => Icons.bed_outlined,
      ReservationKind.event => Icons.confirmation_number_outlined,
      ReservationKind.other => Icons.bookmark_border_rounded,
      ReservationKind.bus => Icons.directions_bus_outlined,
      ReservationKind.train => Icons.train_outlined,
      ReservationKind.drive => Icons.directions_car_outlined,
    };

String reservationKindLabel(ReservationKind kind) => switch (kind) {
      ReservationKind.flight => 'Flight',
      ReservationKind.stay => 'Stay',
      ReservationKind.event => 'Event',
      ReservationKind.other => 'Other',
      ReservationKind.bus => 'Bus',
      ReservationKind.train => 'Train',
      ReservationKind.drive => 'Drive',
    };

String _groupOf(Reservation item) {
  if (item.routed) return 'Getting there';
  if (item.kind == ReservationKind.stay) return 'Stays';
  return 'Activities';
}

int _groupRank(Reservation item) {
  if (item.routed) return 0;
  if (item.kind == ReservationKind.stay) return 1;
  return 2;
}

/// Flights, stays, and events saved for the trip, with their tickets and
/// confirmations attached.
class ReservationsScreen extends ConsumerStatefulWidget {
  const ReservationsScreen({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<ReservationsScreen> createState() => _ReservationsScreenState();
}

class _ReservationsScreenState extends ConsumerState<ReservationsScreen> {
  ReservationKind? _filter;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(reservationsProvider(widget.slug));
    final canEdit = ref.watch(tripInfoProvider(widget.slug)).value?.canEdit ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('Reservations')),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/plans/${widget.slug}/reservations/new'),
              backgroundColor: ThColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add'),
            )
          : null,
      body: async.when(
        loading: () => const ThLoading(rows: 3),
        error: (e, _) => ThEmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load reservations',
          message: apiErrorMessage(e),
          action: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
            onPressed: () => ref.invalidate(reservationsProvider(widget.slug)),
            child: const Text('Try again'),
          ),
        ),
        data: (all) {
          if (all.isEmpty) {
            return ThEmptyState(
              icon: Icons.confirmation_number_outlined,
              title: 'No reservations yet',
              message: canEdit
                  ? 'Save flights, stays, and event tickets here so everyone on the trip can find them.'
                  : 'Nothing has been saved to this trip yet.',
            );
          }
          final shown = (_filter == null ? [...all] : all.where((r) => r.kind == _filter).toList())
            ..sort((a, b) {
              final group = _groupRank(a).compareTo(_groupRank(b));
              if (_filter == null && group != 0) return group;
              return a.startAt.compareTo(b.startAt);
            });
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(reservationsProvider(widget.slug));
              await ref.read(reservationsProvider(widget.slug).future);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
              children: [
                SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final kind in [null, ...ReservationKind.values])
                        Padding(
                          padding: const EdgeInsets.only(right: 8, top: 4, bottom: 4),
                          child: ChoiceChip(
                            label: Text(kind == null ? 'All' : reservationKindLabel(kind)),
                            selected: _filter == kind,
                            onSelected: (_) => setState(() => _filter = kind),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                ..._nudges(context, all),
                if (shown.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('Nothing of that type.', textAlign: TextAlign.center, style: TextStyle(color: ThColors.muted)),
                  ),
                for (final (i, item) in shown.indexed) ...[
                  if (_filter == null && (i == 0 || _groupOf(shown[i - 1]) != _groupOf(item)))
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 8),
                      child: Text(_groupOf(item), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  FadeSlideIn.index(
                    i,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _ReservationCard(
                        item: item,
                        onTap: () => _open(context, item, canEdit),
                        onExpense: item.costInr != null && item.costInr! > 0
                            ? () => context.push(
                                  '/plans/${widget.slug}/expenses/new?title=${Uri.encodeComponent(item.title)}&amount=${item.costInr}',
                                )
                            : null,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  List<Widget> _nudges(BuildContext context, List<Reservation> all) {
    final info = ref.watch(tripInfoProvider(widget.slug)).value;
    final days = info?.details?.days ?? 0;
    final stays = all.where((item) => item.kind == ReservationKind.stay && item.status == ReservationStatus.booked);
    final covered = stays.isNotEmpty;
    final outbound = all.where((item) => item.direction == 'outbound');
    final returning = all.any((item) => item.direction == 'return');
    final notes = <String>[
      if (days > 1 && !covered) 'No stay covers these nights yet.',
      if (outbound.isNotEmpty && !returning) 'There is no return leg yet.',
      if (all.any((item) => item.status == ReservationStatus.toBook)) 'Some bookings are still to do.',
    ];
    if (notes.isEmpty) return const [];
    return [
      for (final note in notes)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: ThColors.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            child: ListTile(
              dense: true,
              title: Text(note, style: const TextStyle(fontSize: 13.5)),
              trailing: note.contains('stay') || note.contains('to do')
                  ? TextButton(onPressed: () => context.push('/deals'), child: const Text('Deals'))
                  : null,
            ),
          ),
        ),
    ];
  }

  void _open(BuildContext context, Reservation item, bool canEdit) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ReservationSheet(slug: widget.slug, item: item, canEdit: canEdit),
    );
  }
}

class _ReservationCard extends StatelessWidget {
  const _ReservationCard({required this.item, required this.onTap, this.onExpense});

  final Reservation item;
  final VoidCallback onTap;
  final VoidCallback? onExpense;

  String get _when {
    if (item.startAt.isEmpty) return 'Date to be added';
    final start = formatWhen(item.startAt);
    return item.endAt.isEmpty ? start : '$start → ${formatWhen(item.endAt)}';
  }

  String get _where {
    if (item.routed) {
      return [item.fromPlace, item.toPlace].where((e) => e.isNotEmpty).join(' → ');
    }
    return item.location;
  }

  @override
  Widget build(BuildContext context) {
    final where = _where;
    return Pressable(
      onTap: onTap,
      child: TripCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: ThColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(reservationIcon(item.kind), color: ThColors.primary),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 3),
                  Text(_when, style: const TextStyle(color: ThColors.muted, fontSize: 13)),
                  if (where.isNotEmpty)
                    Text(where, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: ThColors.muted, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _Pill(
                        item.status == ReservationStatus.booked ? Icons.check_rounded : Icons.schedule_rounded,
                        item.status.label,
                      ),
                      if (item.simulated) const _Pill(Icons.info_outline_rounded, 'Sample, verify'),
                      if (item.confirmationCode.isNotEmpty) _Pill(Icons.tag_rounded, item.confirmationCode),
                      if (item.attachments.isNotEmpty)
                        _Pill(Icons.attach_file_rounded, '${item.attachments.length} ${item.attachments.length == 1 ? 'file' : 'files'}'),
                      if (item.costInr != null && item.costInr! > 0) _Pill(Icons.payments_outlined, formatInrExact(item.costInr!)),
                      if (onExpense != null)
                        TextButton(onPressed: onExpense, child: const Text('Add to expenses')),
                    ],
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

class _Pill extends StatelessWidget {
  const _Pill(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: ThColors.border.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: ThColors.muted),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Everything about one reservation, with its files to open.
class ReservationSheet extends ConsumerWidget {
  const ReservationSheet({super.key, required this.slug, required this.item, required this.canEdit});

  final String slug;
  final Reservation item;
  final bool canEdit;

  Future<void> _openFile(BuildContext context, WidgetRef ref, TripAttachment file) async {
    try {
      final url = await ref.read(tripRepositoryProvider).attachmentUrl(slug, file.id);
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) showNote(context, 'No app can open that file');
    } catch (e) {
      if (context.mounted) showNote(context, apiErrorMessage(e, 'Could not open that file'));
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Delete this reservation?'),
        content: const Text('Its attached files are deleted too. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(dialog).pop(true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(tripRepositoryProvider).deleteReservation(slug, item.id);
      ref.invalidate(reservationsProvider(slug));
      if (context.mounted) Navigator.of(context).pop();
    } catch (e) {
      if (context.mounted) showNote(context, apiErrorMessage(e, 'Could not delete that'));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget row(String label, String value) => value.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 104, child: Text(label, style: const TextStyle(color: ThColors.muted))),
                Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.35))),
              ],
            ),
          );

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(reservationIcon(item.kind), color: ThColors.primary),
                  const SizedBox(width: 8),
                  Text(reservationKindLabel(item.kind).toUpperCase(),
                      style: const TextStyle(color: ThColors.muted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                ],
              ),
              const SizedBox(height: 6),
              Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 22, height: 1.2)),
              const SizedBox(height: 16),
              row(item.kind == ReservationKind.stay ? 'Check-in' : 'Starts', formatWhen(item.startAt)),
              row(item.kind == ReservationKind.stay ? 'Check-out' : 'Ends', formatWhen(item.endAt)),
              if (item.routed) ...[
                row('From', item.fromPlace),
                row('To', item.toPlace),
              ] else
                row('Where', item.location),
              row('Booked with', item.provider),
              if (item.confirmationCode.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      const SizedBox(width: 104, child: Text('Confirmation', style: TextStyle(color: ThColors.muted))),
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: item.confirmationCode));
                            showNote(context, 'Copied ${item.confirmationCode}');
                          },
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(item.confirmationCode,
                                    style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.6)),
                              ),
                              const SizedBox(width: 6),
                              const Icon(Icons.copy_rounded, size: 15, color: ThColors.muted),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              row('Cost', item.costInr == null ? '' : formatInrExact(item.costInr!)),
              if (item.costInr != null && item.costInr! > 0)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      context.push(
                        '/plans/$slug/expenses/new?title=${Uri.encodeComponent(item.title)}&amount=${item.costInr}',
                      );
                    },
                    child: const Text('Add to expenses'),
                  ),
                ),
              row('Notes', item.notes),
              if (item.attachments.isNotEmpty) ...[
                const SizedBox(height: 6),
                const Text('Files', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                for (final file in item.attachments)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Pressable(
                      onTap: () => _openFile(context, ref, file),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: ThColors.background.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            Icon(file.isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined, color: ThColors.primary),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(file.fileName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  Text(fileSize(file.sizeBytes), style: const TextStyle(color: ThColors.muted, fontSize: 12)),
                                ],
                              ),
                            ),
                            const Icon(Icons.open_in_new_rounded, size: 18, color: ThColors.muted),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
              if (canEdit) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _delete(context, ref),
                        icon: const Icon(Icons.delete_outline_rounded),
                        label: const Text('Delete'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          context.push('/plans/$slug/reservations/${item.id}');
                        },
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Edit'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
