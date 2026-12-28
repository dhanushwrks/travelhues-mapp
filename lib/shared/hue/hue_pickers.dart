import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPicker;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'hue_kit.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// Thu 12 Mar
String _short(DateTime d) =>
    '${_weekdays[d.weekday - 1].substring(0, 3)} ${d.day} ${_months[d.month - 1].substring(0, 3)}';

/// 12 March 2031
String longDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

String _two(int n) => '$n'.padLeft(2, '0');

/// Something to pick: a small label, what is chosen, and one tap to change it.
class HueField extends StatelessWidget {
  const HueField({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.placeholder = 'Add',
  });
  final IconData icon;
  final String label;
  final String value;
  final String placeholder;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '$label, ${value.isEmpty ? 'not set' : value}',
    excludeSemantics: true,
    onTap: onTap,
    child: Material(
      color: Hue.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Hue.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 20, color: Hue.link),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(12, color: Hue.muted),
                    ),
                    Text(
                      value.isEmpty ? placeholder : value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(
                        15,
                        weight: value.isEmpty
                            ? FontWeight.w500
                            : FontWeight.w700,
                        color: value.isEmpty ? Hue.muted : Hue.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// ───────────────────────────── Time ─────────────────────────────

/// A time as HH:MM, or empty.
class TimeField extends StatelessWidget {
  const TimeField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => HueField(
    icon: Icons.schedule_rounded,
    label: label,
    value: value,
    onTap: () async {
      final picked = await showHueTime(context, title: label, value: value);
      if (picked != null && picked != value) onChanged(picked);
    },
  );
}

/// "HH:MM", empty when the time was taken away, or null when closed.
Future<String?> showHueTime(
  BuildContext context, {
  required String title,
  String value = '',
  bool clearable = true,
}) {
  final parts = value.split(':');
  final set = parts.length == 2;
  return showHueSheet<String>(
    context,
    title: title,
    builder: (_, _) => _TimeWheels(
      hour: (set ? int.tryParse(parts[0]) ?? 9 : 9).clamp(0, 23),
      minute: (set ? int.tryParse(parts[1]) ?? 0 : 0).clamp(0, 59),
      clearable: clearable && set,
    ),
  );
}

/// How people say it: "6:30 in the evening".
String spokenTime(int hour, int minute) {
  final part = switch (hour) {
    < 5 => 'at night',
    < 12 => 'in the morning',
    < 17 => 'in the afternoon',
    < 21 => 'in the evening',
    _ => 'at night',
  };
  if (minute == 0 && hour == 0) return 'Midnight';
  if (minute == 0 && hour == 12) return 'Noon';
  final h = hour % 12 == 0 ? 12 : hour % 12;
  return '$h:${_two(minute)} $part';
}

class _TimeWheels extends StatefulWidget {
  const _TimeWheels({
    required this.hour,
    required this.minute,
    required this.clearable,
  });
  final int hour;
  final int minute;
  final bool clearable;

  @override
  State<_TimeWheels> createState() => _TimeWheelsState();
}

class _TimeWheelsState extends State<_TimeWheels> {
  late int _hour = widget.hour;
  late int _minute = widget.minute;
  late final _hours = FixedExtentScrollController(initialItem: _hour);
  late final _minutes = FixedExtentScrollController(initialItem: _minute);

  @override
  void dispose() {
    _hours.dispose();
    _minutes.dispose();
    super.dispose();
  }

  /// The wheel has no end, so it turns the short way round.
  void _turnTo(int minute) {
    final at = _minutes.selectedItem;
    var by = (minute - at) % 60;
    if (by > 30) by -= 60;
    if (by == 0) return;
    _minutes.animateToItem(
      at + by,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _wheel(
    FixedExtentScrollController controller,
    int count,
    int selected,
    String name,
    ValueChanged<int> onChanged,
  ) => SizedBox(
    width: 84,
    child: Semantics(
      label: name,
      value: _two(selected),
      increasedValue: _two((selected + 1) % count),
      decreasedValue: _two((selected - 1) % count),
      onIncrease: () => controller.jumpToItem(controller.selectedItem + 1),
      onDecrease: () => controller.jumpToItem(controller.selectedItem - 1),
      excludeSemantics: true,
      child: CupertinoPicker(
        scrollController: controller,
        itemExtent: 48,
        looping: true,
        squeeze: 1.1,
        diameterRatio: 1.6,
        selectionOverlay: const SizedBox.shrink(),
        onSelectedItemChanged: (i) {
          HapticFeedback.selectionClick();
          onChanged(i % count);
        },
        children: [
          for (var i = 0; i < count; i++)
            Center(
              child: Text(
                _two(i),
                textScaler: TextScaler.noScaling,
                style: Hue.body(
                  26,
                  weight: i == selected ? FontWeight.w700 : FontWeight.w500,
                  color: i == selected ? Hue.ink : Hue.faint,
                ),
              ),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        liveRegion: true,
        child: Text(
          spokenTime(_hour, _minute),
          style: Hue.body(15, color: Hue.link, weight: FontWeight.w600),
        ),
      ),
      const SizedBox(height: 8),
      SizedBox(
        height: 192,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              height: 52,
              decoration: BoxDecoration(
                color: Hue.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Hue.line),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _wheel(
                  _hours,
                  24,
                  _hour,
                  'Hour',
                  (v) => setState(() => _hour = v),
                ),
                Text(
                  ':',
                  textScaler: TextScaler.noScaling,
                  style: Hue.body(26, weight: FontWeight.w700),
                ),
                _wheel(
                  _minutes,
                  60,
                  _minute,
                  'Minutes',
                  (v) => setState(() => _minute = v),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final m in const [0, 15, 30, 45])
            HueChip(
              ':${_two(m)}',
              selected: _minute == m,
              onTap: () => _turnTo(m),
            ),
        ],
      ),
      const SizedBox(height: 16),
      HueButton(
        'Set ${_two(_hour)}:${_two(_minute)}',
        onPressed: () =>
            Navigator.of(context).pop('${_two(_hour)}:${_two(_minute)}'),
      ),
      if (widget.clearable)
        TextButton(
          onPressed: () => Navigator.of(context).pop(''),
          child: Text(
            'Remove the time',
            style: Hue.body(14, weight: FontWeight.w600, color: Hue.muted),
          ),
        ),
    ],
  );
}

// ───────────────────────────── A date years away ─────────────────────────────

/// A date far from today, such as a passport's expiry: three wheels instead of
/// scrolling through years of months.
Future<DateTime?> showHueFarDate(
  BuildContext context, {
  required String title,
  required DateTime value,
  required int firstYear,
  required int lastYear,
}) => showHueSheet<DateTime>(
  context,
  title: title,
  builder: (_, _) =>
      _DateWheels(value: value, firstYear: firstYear, lastYear: lastYear),
);

class _DateWheels extends StatefulWidget {
  const _DateWheels({
    required this.value,
    required this.firstYear,
    required this.lastYear,
  });
  final DateTime value;
  final int firstYear;
  final int lastYear;

  @override
  State<_DateWheels> createState() => _DateWheelsState();
}

class _DateWheelsState extends State<_DateWheels> {
  late int _day = widget.value.day;
  late int _month = widget.value.month;
  late int _year = widget.value.year.clamp(widget.firstYear, widget.lastYear);
  late final _days = FixedExtentScrollController(initialItem: _day - 1);
  late final _monthWheel = FixedExtentScrollController(initialItem: _month - 1);
  late final _years = FixedExtentScrollController(
    initialItem: _year - widget.firstYear,
  );

  /// 31 February is the last day of February.
  DateTime get _date => DateTime(
    _year,
    _month,
    math.min(_day, DateTime(_year, _month + 1, 0).day),
  );

  @override
  void dispose() {
    _days.dispose();
    _monthWheel.dispose();
    _years.dispose();
    super.dispose();
  }

  Widget _wheel(
    String name,
    int flex,
    FixedExtentScrollController controller,
    List<String> values,
    int selected,
    ValueChanged<int> onChanged,
  ) => Expanded(
    flex: flex,
    child: Semantics(
      label: name,
      value: values[selected],
      increasedValue: values[math.min(selected + 1, values.length - 1)],
      decreasedValue: values[math.max(selected - 1, 0)],
      onIncrease: () =>
          controller.jumpToItem(math.min(selected + 1, values.length - 1)),
      onDecrease: () => controller.jumpToItem(math.max(selected - 1, 0)),
      excludeSemantics: true,
      child: CupertinoPicker(
        scrollController: controller,
        itemExtent: 48,
        squeeze: 1.1,
        diameterRatio: 1.6,
        selectionOverlay: const SizedBox.shrink(),
        onSelectedItemChanged: (i) {
          HapticFeedback.selectionClick();
          onChanged(i);
        },
        children: [
          for (final (i, v) in values.indexed)
            Center(
              child: Text(
                v,
                maxLines: 1,
                textScaler: TextScaler.noScaling,
                style: Hue.body(
                  20,
                  weight: i == selected ? FontWeight.w700 : FontWeight.w500,
                  color: i == selected ? Hue.ink : Hue.faint,
                ),
              ),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: 192,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              height: 52,
              decoration: BoxDecoration(
                color: Hue.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Hue.line),
              ),
            ),
            Row(
              children: [
                _wheel(
                  'Day',
                  2,
                  _days,
                  [for (var d = 1; d <= 31; d++) '$d'],
                  _day - 1,
                  (i) => setState(() => _day = i + 1),
                ),
                _wheel(
                  'Month',
                  4,
                  _monthWheel,
                  _months,
                  _month - 1,
                  (i) => setState(() => _month = i + 1),
                ),
                _wheel(
                  'Year',
                  3,
                  _years,
                  [
                    for (var y = widget.firstYear; y <= widget.lastYear; y++)
                      '$y',
                  ],
                  _year - widget.firstYear,
                  (i) => setState(() => _year = widget.firstYear + i),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      HueButton(
        'Set ${longDate(_date)}',
        onPressed: () => Navigator.of(context).pop(_date),
      ),
    ],
  );
}

// ───────────────────────────── Days of a trip ─────────────────────────────

/// One day of a trip, for [HueDayPicker].
class TripDayOption {
  const TripDayOption({
    required this.n,
    this.dow = '',
    this.num = '',
    this.label = '',
    this.place = '',
  });
  final int n;

  /// Both empty while the trip has no dates.
  final String dow;
  final String num;
  final String label;
  final String place;
}

/// Every day of the trip in one row: swipe and tap, no list to open.
class HueDayPicker extends StatefulWidget {
  const HueDayPicker({
    super.key,
    required this.days,
    required this.value,
    required this.onChanged,
    this.label = 'Day',
    this.hint = 'Pick the day',
  });
  final List<TripDayOption> days;

  /// The day number. Anything else: none picked yet.
  final int value;
  final ValueChanged<int>? onChanged;
  final String label;

  /// Said while no day is picked.
  final String hint;

  @override
  State<HueDayPicker> createState() => _HueDayPickerState();
}

class _HueDayPickerState extends State<HueDayPicker> {
  static const _step = 62.0;
  late final _scroll = ScrollController(initialScrollOffset: _offset);

  double get _offset {
    final at = widget.days.indexWhere((d) => d.n == widget.value);
    return math.max(0, (at - 1.5) * _step);
  }

  @override
  void didUpdateWidget(HueDayPicker old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        math.min(_offset, _scroll.position.maxScrollExtent),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.days.where((d) => d.n == widget.value).firstOrNull;
    final said = on == null
        ? widget.hint
        : [
            if (on.num.isEmpty) 'Day ${on.n}' else on.label,
            if (on.num.isNotEmpty) 'day ${on.n}',
            on.place,
          ].where((e) => e.isNotEmpty).join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(widget.label, style: Hue.body(14, weight: FontWeight.w700)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                said,
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(13, color: on == null ? Hue.warn : Hue.muted),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 60,
          child: ListView.builder(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            itemExtent: _step,
            itemCount: widget.days.length,
            itemBuilder: (_, i) => _tile(widget.days[i]),
          ),
        ),
      ],
    );
  }

  Widget _tile(TripDayOption d) {
    final on = d.n == widget.value;
    final change = widget.onChanged;
    void pick() {
      HapticFeedback.selectionClick();
      change!(d.n);
    }

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        selected: on,
        enabled: change != null,
        label: [
          'Day ${d.n}',
          d.label,
          d.place,
        ].where((e) => e.isNotEmpty).join(', '),
        excludeSemantics: true,
        onTap: change == null ? null : pick,
        child: GestureDetector(
          onTap: change == null ? null : pick,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? Hue.brand : Hue.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: on ? Hue.brand : Hue.line),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                children: [
                  Text(
                    d.num.isEmpty ? 'Day' : d.dow,
                    style: Hue.body(12, color: on ? Colors.white : Hue.muted),
                  ),
                  Text(
                    d.num.isEmpty ? '${d.n}' : d.num,
                    style: Hue.body(
                      17,
                      weight: FontWeight.w700,
                      color: on ? Colors.white : Hue.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────────── Dates ─────────────────────────────

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Whole days, whatever the clocks do in between.
int _between(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// The first and the last day, on one calendar. Null when closed.
///
/// With [earlier], a quiet [earlierLabel] opens the days before [first] too,
/// back to that date. With [openEarlier] they are there from the start.
Future<DateTimeRange?> showHueDates(
  BuildContext context, {
  required String title,
  String sub = '',
  required DateTime first,
  required DateTime last,
  DateTimeRange? value,
  String startLabel = 'First day',
  String endLabel = 'Last day',
  DateTime? earlier,
  String earlierLabel = '',
  bool openEarlier = false,
}) => showHueSheet<DateTimeRange>(
  context,
  title: title,
  sub: sub,
  builder: (_, _) => _Calendar(
    first: _day(first),
    last: _day(last),
    start: value == null ? null : _day(value.start),
    end: value == null ? null : _day(value.end),
    range: true,
    startLabel: startLabel,
    endLabel: endLabel,
    earlier: earlier == null ? null : _day(earlier),
    earlierLabel: earlierLabel,
    openEarlier: openEarlier,
  ),
);

/// One date. With [span], the days that follow are marked too, so a trip of
/// seven days shows where it ends.
Future<DateTime?> showHueDate(
  BuildContext context, {
  required String title,
  String sub = '',
  required DateTime first,
  required DateTime last,
  DateTime? value,
  int span = 1,
  DateTime? earlier,
  String earlierLabel = '',
}) async => (await showHueSheet<DateTimeRange>(
  context,
  title: title,
  sub: sub,
  builder: (_, _) => _Calendar(
    first: _day(first),
    last: _day(last),
    start: value == null ? null : _day(value),
    end: null,
    range: false,
    span: span,
    earlier: earlier == null ? null : _day(earlier),
    earlierLabel: earlierLabel,
  ),
))?.start;

class _Calendar extends StatefulWidget {
  const _Calendar({
    required this.first,
    required this.last,
    required this.start,
    required this.end,
    required this.range,
    this.span = 1,
    this.startLabel = '',
    this.endLabel = '',
    this.earlier,
    this.earlierLabel = '',
    this.openEarlier = false,
  });
  final DateTime? earlier;
  final String earlierLabel;
  final bool openEarlier;
  final DateTime first;
  final DateTime last;
  final DateTime? start;
  final DateTime? end;
  final bool range;
  final int span;
  final String startLabel;
  final String endLabel;

  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  static const _cell = 46.0;
  static const _head = 44.0;

  /// The days before `first` are open too.
  late bool _past =
      widget.earlier != null &&
      (widget.openEarlier || (widget.start?.isBefore(widget.first) ?? false));
  DateTime get _first => _past ? widget.earlier! : widget.first;

  late DateTime? _start = _inside(widget.start);
  late DateTime? _end = widget.range && _start != null
      ? _inside(widget.end)
      : null;
  int get _count => _indexOf(widget.last) + 1;
  late var _scroll = _controller();

  /// The year on screen, for the chips.
  late int _year = (_start ?? DateTime.now()).year;

  DateTime? _inside(DateTime? d) =>
      d == null || d.isBefore(_first) || d.isAfter(widget.last)
      ? null
      : d;

  DateTime _month(int i) => DateTime(_first.year, _first.month + i);
  int _indexOf(DateTime d) =>
      (d.year - _first.year) * 12 + d.month - _first.month;
  int _blanks(DateTime month) => month.weekday - 1;
  int _length(DateTime month) => DateTime(month.year, month.month + 1, 0).day;
  double _height(int i) =>
      _head + ((_blanks(_month(i)) + _length(_month(i))) / 7).ceil() * _cell;

  double _offsetOf(int month) {
    var sum = 0.0;
    for (var i = 0; i < month; i++) {
      sum += _height(i);
    }
    return sum;
  }

  /// Opens on the month that is chosen, or on this one.
  ScrollController _controller() {
    final at = _start ?? (_past ? widget.first : null);
    return ScrollController(
      initialScrollOffset: at == null ? 0 : _offsetOf(_indexOf(at)),
    )..addListener(_onScroll);
  }

  void _onScroll() {
    if (!_past) return;
    var left = _scroll.offset + _cell;
    var i = 0;
    while (i < _count - 1 && left > _height(i)) {
      left -= _height(i++);
    }
    final year = _month(i).year;
    if (year != _year) setState(() => _year = year);
  }

  /// Opens the days before `first`, with this month still on screen.
  void _openEarlier() {
    HapticFeedback.selectionClick();
    final old = _scroll;
    setState(() {
      _past = true;
      _year = (_start ?? widget.first).year;
      _scroll = _controller();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _toYear(int year) {
    final from = math.max(0, _indexOf(DateTime(year)));
    _scroll.jumpTo(
      math.min(_offsetOf(from), _scroll.position.maxScrollExtent),
    );
  }

  /// The last marked day.
  DateTime? get _until => widget.range
      ? _end
      : _start == null || widget.span < 2
      ? null
      : DateTime(_start!.year, _start!.month, _start!.day + widget.span - 1);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _tap(DateTime d) {
    HapticFeedback.selectionClick();
    setState(() {
      final open =
          widget.range &&
          _start != null &&
          _end == null &&
          !d.isBefore(_start!);
      if (open) {
        _end = d;
      } else {
        _start = d;
        _end = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final start = _start;
    final until = _until;
    final days = start == null || until == null
        ? 0
        : _between(start, until) + 1;
    final ready = start != null && (!widget.range || _end != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.range) ...[
          Row(
            children: [
              Expanded(child: _side(widget.startLabel, start, start == null)),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 18,
                  color: Hue.muted,
                ),
              ),
              Expanded(
                child: _side(
                  widget.endLabel,
                  _end,
                  start != null && _end == null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        if (widget.earlier != null) ...[
          _past ? _years() : _earlierButton(),
          const SizedBox(height: 10),
        ],
        ExcludeSemantics(
          child: Row(
            children: [
              for (final d in _weekdays)
                Expanded(
                  child: Text(
                    d.substring(0, 2),
                    textAlign: TextAlign.center,
                    style: Hue.body(12, color: Hue.muted),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Divider(height: 1, color: Hue.hair),
        SizedBox(
          height: math.min(360, MediaQuery.sizeOf(context).height * 0.42),
          child: ListView.builder(
            key: ValueKey(_past),
            controller: _scroll,
            itemCount: _count,
            itemExtentBuilder: (i, _) => i < _count ? _height(i) : null,
            itemBuilder: (_, i) => _monthView(_month(i)),
          ),
        ),
        const SizedBox(height: 12),
        HueButton(
          !ready
              ? start == null
                    ? 'Pick ${widget.range ? 'the first day' : 'a date'}'
                    : 'Now pick the last day'
              : days > 1
              ? widget.range
                    ? 'Done, $days days'
                    : '${_short(start)} to ${_withYear(until!)}'
              : widget.range
              ? 'Done, 1 day'
              : _withYear(start),
          onPressed: ready
              ? () =>
                    Navigator.of(context)
                        .pop(DateTimeRange(start: start, end: _end ?? start))
              : null,
        ),
      ],
    );
  }

  /// Looking back, the year is part of the date.
  String _withYear(DateTime d) => '${_short(d)}${_past ? ' ${d.year}' : ''}';

  Widget _earlierButton() => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: _openEarlier,
      style: TextButton.styleFrom(
        foregroundColor: Hue.link,
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 4),
      ),
      icon: const Icon(Icons.history_rounded, size: 18),
      label: Text(
        widget.earlierLabel,
        style: Hue.body(13, weight: FontWeight.w700, color: Hue.link),
      ),
    ),
  );

  /// This year and the ones before: a tap jumps there.
  Widget _years() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (var y = widget.first.year; y >= widget.earlier!.year; y--)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: HueChip(
              '$y',
              selected: _year == y,
              onTap: () => _toYear(y),
            ),
          ),
      ],
    ),
  );

  Widget _side(String label, DateTime? d, bool next) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: Hue.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: next ? Hue.brand : Hue.line,
        width: next ? 1.5 : 1,
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Hue.body(12, color: Hue.muted)),
        Text(
          d == null
              ? 'Pick a day'
              : _withYear(d),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Hue.body(
            15,
            weight: d == null ? FontWeight.w500 : FontWeight.w700,
            color: d == null ? Hue.muted : Hue.ink,
          ),
        ),
      ],
    ),
  );

  Widget _monthView(DateTime month) {
    final blanks = _blanks(month);
    final length = _length(month);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _head,
          child: Align(
            alignment: const Alignment(-1, 0.4),
            child: Text(
              '${_months[month.month - 1]} ${month.year}',
              style: Hue.body(15, weight: FontWeight.w700),
            ),
          ),
        ),
        for (var week = 0; week * 7 < blanks + length; week++)
          SizedBox(
            height: _cell,
            child: Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: switch (week * 7 + i - blanks + 1) {
                      final n when n < 1 || n > length =>
                        const SizedBox.shrink(),
                      final n => _dayCell(DateTime(month.year, month.month, n)),
                    },
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _dayCell(DateTime d) {
    final off = d.isBefore(_first) || d.isAfter(widget.last);
    final until = _until;
    final isStart = d == _start;
    final isEnd = d == until;
    final edge = isStart || (isEnd && widget.range);
    final inside =
        _start != null &&
        until != null &&
        !d.isBefore(_start!) &&
        !d.isAfter(until);
    final now = DateTime.now();
    final today = d == DateTime(now.year, now.month, now.day);
    return Semantics(
      button: true,
      enabled: !off,
      selected: inside || edge,
      label:
          '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} ${d.year}',
      excludeSemantics: true,
      onTap: off ? null : () => _tap(d),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: off ? null : () => _tap(d),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (inside && _start != until)
              Container(
                height: 40,
                margin: EdgeInsets.only(
                  left: isStart ? 6 : 0,
                  right: isEnd ? 6 : 0,
                ),
                decoration: BoxDecoration(
                  color: Hue.brandSoft,
                  borderRadius: BorderRadius.horizontal(
                    left: Radius.circular(isStart || d.weekday == 1 ? 20 : 0),
                    right: Radius.circular(isEnd || d.weekday == 7 ? 20 : 0),
                  ),
                ),
              ),
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: edge ? Hue.brand : null,
                border: today && !edge ? Border.all(color: Hue.brand) : null,
              ),
              child: Text(
                '${d.day}',
                textScaler: MediaQuery.textScalerOf(context)
                    .clamp(maxScaleFactor: 1.3),
                style: Hue.body(
                  15,
                  weight: inside || edge ? FontWeight.w700 : FontWeight.w500,
                  color: edge
                      ? Colors.white
                      : off
                      ? Hue.faint
                      : Hue.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
