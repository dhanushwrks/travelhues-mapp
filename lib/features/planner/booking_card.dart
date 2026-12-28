import 'package:flutter/material.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart';
import 'planner_models.dart';
import 'travel_booking.dart';

String bookingKindName(String kind) => switch (kind) {
  'Commute' => 'Transfer',
  'Activity' => 'Tour or ticket',
  'Food' => 'Restaurant',
  _ => kind,
};

/// A booking on the review step: in or out, and open for changes or not.
class BookingDraft {
  BookingDraft(this.booking, {this.edit = false});
  final FoundBooking booking;
  bool keep = true;
  bool edit;

  /// The traveler picked the day, so the date on the ticket no longer decides.
  bool ownDay = false;
}

/// What can take them home on the day after the trip.
bool _takesAway(FoundBooking b) =>
    const {'Flight', 'Train', 'Ferry'}.contains(b.kind) || b.after.isNotEmpty;

/// The days a booking can go on. A way home may be on the day after the last
/// one, which is not on the trip until it is saved.
List<PlanDay> daysFor(List<PlanDay> days, FoundBooking b) {
  if (days.length < 2 || days.last.homeward || !_takesAway(b)) return days;
  final last = days.last;
  final date = DateTime.tryParse(last.date);
  final next = date == null
      ? null
      : DateTime(date.year, date.month, date.day + 1);
  return [
    ...days,
    PlanDay(
      n: last.n + 1,
      date: next == null ? '' : ymd(next),
      dow: next == null ? 'Day' : shortDate(next).split(' ').first,
      num: '${next?.day ?? last.n + 1}',
      label: next == null ? 'Day ${last.n + 1}' : shortDate(next),
      place: 'Home',
      stay: '',
      last: false,
      items: const [],
      homeward: true,
    ),
  ];
}

/// What saving it on the day after the trip does. Empty for any other day.
String afterTripWords(List<PlanDay> days, FoundBooking b, int day) {
  if (days.isEmpty || day != days.last.n + 1) return '';
  if (b.time.isNotEmpty && b.time.compareTo('05:00') < 0) {
    return 'You leave in the night, so you need no hotel on day ${days.last.n}.';
  }
  final left =
      b.after == 'night' ||
      days.last.items.any(
        (i) => i.done && const {'Flight', 'Train', 'Ferry'}.contains(i.kind),
      );
  return left
      ? 'This is on the day you get home.'
      : 'Your trip gets one day longer, with a night more to book.';
}

class BookingCard extends StatelessWidget {
  const BookingCard({
    super.key,
    required this.row,
    required this.many,
    required this.day,
    required this.days,
    required this.onChanged,
    this.note = '',
    this.locked = false,
  });
  final BookingDraft row;

  /// Under the facts, such as what it replaces.
  final String note;

  /// Only to read.
  final bool locked;
  final bool many;

  /// -1: the date on the ticket decides. 0: not known.
  final int day;
  final List<PlanDay> days;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final b = row.booking;
    final open = daysFor(days, b);
    final on = open.where((d) => d.n == day).firstOrNull;
    final after = afterTripWords(days, b, day);
    // An old ticket says its year.
    final now = DateTime.now();
    final year = DateTime.tryParse(b.date)?.year ?? now.year;
    final when = day < 0
        ? [b.dateLabel, if (b.dateLabel.isNotEmpty && year < now.year) '$year'].join(' ')
        : on == null
        ? (b.dateLabel.isEmpty
              ? 'Pick a day'
              : days.first.date.isEmpty
              ? '${b.dateLabel}: pick a day'
              : '${b.dateLabel} is not on this trip: pick a day')
        : on.date.isEmpty
        ? 'Day ${on.n}'
        : on.label;
    final facts = [
      when,
      if (b.time.isNotEmpty)
        b.endTime.isEmpty
            ? b.time
            : '${b.time} to ${b.endTime}${b.nextDay ? ' the next day' : ''}',
      if (b.kind == 'Stay')
        '${b.nights < 1 ? 1 : b.nights} ${b.nights > 1 ? 'nights' : 'night'}',
    ].where((e) => e.isNotEmpty).join(' · ');
    void set(VoidCallback change) {
      change();
      onChanged();
    }

    return HueCard(
      padding: const EdgeInsets.all(12),
      border: row.keep && day == 0 ? Hue.warn : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              KindMark(b.kind, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.title.isEmpty ? bookingKindName(b.kind) : b.title,
                      style: Hue.body(15, weight: FontWeight.w700),
                    ),
                    Text(
                      facts,
                      style: Hue.body(
                        13,
                        color: day == 0 ? Hue.warn : Hue.ink2,
                        height: 1.35,
                      ),
                    ),
                    if (b.reference.isNotEmpty && !row.edit)
                      Text(
                        'Code ${b.reference}',
                        style: Hue.body(13, color: Hue.link),
                      ),
                    if (after.isNotEmpty)
                      Text(
                        after,
                        style: Hue.body(13, color: Hue.green, height: 1.35),
                      ),
                    if (note.isNotEmpty)
                      Text(
                        note,
                        style: Hue.body(13, color: Hue.green, height: 1.35),
                      ),
                  ],
                ),
              ),
              if (!row.edit && !locked)
                IconButton(
                  tooltip: 'Change ${b.title}',
                  icon: Icon(
                    Icons.edit_outlined,
                    size: 20,
                    color: Hue.ink2,
                  ),
                  onPressed: () => set(() => row.edit = true),
                ),
              if (many)
                Checkbox(
                  value: row.keep,
                  activeColor: Hue.brand,
                  semanticLabel: 'Save ${b.title}',
                  onChanged: (v) => set(() => row.keep = v ?? true),
                ),
            ],
          ),
          if (row.edit) ...[
            const SizedBox(height: 12),
            TextFormField(
              initialValue: b.title,
              maxLength: 160,
              textCapitalization: TextCapitalization.sentences,
              style: Hue.body(14),
              decoration: tripInput(switch (b.kind) {
                'Flight' => 'Bengaluru to Bangkok, 6E 1055',
                'Train' => 'Bangkok to Hua Hin',
                'Ferry' => 'Krabi to Koh Phi Phi',
                'Commute' => 'Airport pickup',
                'Food' => 'Table at a restaurant',
                _ => 'Name of the booking',
              }, label: 'What is it?'),
              onChanged: (v) => set(() => b.title = v),
            ),
            const SizedBox(height: 10),
            // No trip picked yet: its days come later.
            if (days.isNotEmpty)
              HueDayPicker(
                days: planDayOptions(open),
                value: day,
                hint: b.dateLabel.isEmpty
                    ? 'Pick the day'
                    : day < 0
                    ? b.dateLabel
                    : '${b.dateLabel}, pick the day',
                onChanged: (n) => set(() {
                  row.ownDay = true;
                  b.day = n;
                }),
              ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TimeField(
                    label: switch (b.kind) {
                      'Flight' || 'Train' || 'Ferry' => 'Departs',
                      'Stay' => 'Check-in time',
                      _ => 'Starts',
                    },
                    value: b.time,
                    onChanged: (v) => set(() => b.time = v),
                  ),
                ),
                if (const {'Flight', 'Train', 'Ferry'}.contains(b.kind)) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: TimeField(
                      // Before it left: that is the next morning.
                      label: b.nextDay ? 'Arrives next day' : 'Arrives',
                      value: b.endTime,
                      onChanged: (v) => set(() => b.endTime = v),
                    ),
                  ),
                ],
              ],
            ),
            if (b.kind == 'Stay') ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Nights',
                      style: Hue.body(14, weight: FontWeight.w700),
                    ),
                  ),
                  HueCounter(
                    text: '${b.nights < 1 ? 1 : b.nights}',
                    lessLabel: 'Fewer nights',
                    moreLabel: 'More nights',
                    onLess: b.nights > 1 ? () => set(() => b.nights--) : null,
                    onMore: b.nights < 30
                        ? () => set(
                            () => b.nights = b.nights < 1 ? 2 : b.nights + 1,
                          )
                        : null,
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            TextFormField(
              initialValue: b.reference,
              maxLength: 60,
              textCapitalization: TextCapitalization.characters,
              style: Hue.body(14),
              decoration: tripInput('Optional', label: 'Booking code or PNR'),
              onChanged: (v) => set(() => b.reference = v),
            ),
          ],
        ],
      ),
    );
  }
}
