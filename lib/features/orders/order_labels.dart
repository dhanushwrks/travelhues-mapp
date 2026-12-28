import '../creator_studio/studio_api.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String dayLabel(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

String timeLabel(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${'${d.minute}'.padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// An API timestamp in the phone's time zone: "Wed 24 Dec, 6:30 PM".
String momentLabel(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  return d == null ? '' : '${dayLabel(d)}, ${timeLabel(d)}';
}

bool isOpenOrder(Json o) =>
    const {'paid', 'in_progress'}.contains(o.s('status'));

/// Paid for, and the creator has not said yes. A Priority DM needs no yes.
bool isWaitingOrder(Json o) =>
    o.s('status') == 'paid' && !const {'dm', 'content'}.contains(o.s('kind'));

/// What the order is waiting for, in the words of the person looking at it.
String statusLabel(Json o) {
  final creator = o.s('role') == 'creator';
  final call = o.s('kind') == 'call';
  return switch (o.s('status')) {
    'pending_payment' => 'Not paid',
    'paid' when isWaitingOrder(o) => creator ? 'To accept' : 'Waiting',
    'in_progress' when o.m('fileAsk')['open'] == true =>
      o.m('fileAsk').i('sent') > 0
          ? 'Files sent'
          : creator
          ? 'Waiting for files'
          : 'Files needed',
    'paid' ||
    'in_progress' when o.s('kind') == 'dm' => creator ? 'New' : 'Sent',
    'in_progress' when call => 'Booked',
    'in_progress' => creator ? 'In progress' : 'Accepted',
    'delivered' => call ? 'Done' : 'Answered',
    'completed' => 'Done',
    'refunded' => 'Refunded',
    'cancelled' => 'Cancelled',
    'expired' => 'Expired',
    final other => other.replaceAll('_', ' '),
  };
}

/// The line under a name in a list of orders.
String orderPreview(Json o) {
  if (o.s('kind') == 'call') return momentLabel(o.m('call').s('startsAt'));
  final d = o.m('details');
  final brief = d.m('brief');
  final trip = [
    brief.s('destination'),
    if (brief.i('days') > 0) '${brief.i('days')} days',
  ].where((v) => v.isNotEmpty).join(', ');
  return [
    d.s('question'),
    trip,
    d.s('note'),
  ].firstWhere((v) => v.isNotEmpty, orElse: () => '');
}

/// How long is left, in the biggest words that are still true: "3 days",
/// "4 h 12 min", "8 min". Empty when it is over.
String leftLabel(DateTime until, DateTime now) {
  final left = until.difference(now);
  if (left <= Duration.zero) return '';
  if (left.inHours >= 48) return '${left.inDays} days';
  if (left.inMinutes < 1) return 'less than a minute';
  final h = left.inHours, m = left.inMinutes % 60;
  return [if (h > 0) '$h h', if (m > 0 && h < 24) '$m min'].join(' ');
}

/// Little enough left to say it in a stronger colour.
bool isSoon(DateTime until, DateTime now) =>
    until.difference(now) < const Duration(hours: 6);

DateTime? orderTime(Json o, String key) =>
    DateTime.tryParse(o.s(key))?.toLocal();

/// Over a group of messages: "Today", "Yesterday", "Mon 28 Dec".
String chatDay(DateTime d, DateTime now) {
  final days = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(d.year, d.month, d.day)).inHours;
  return switch ((days / 24).round()) {
    0 => 'Today',
    1 => 'Yesterday',
    _ => dayLabel(d),
  };
}

/// In a list: the time today, else the day.
String shortMoment(DateTime d, DateTime now) =>
    chatDay(d, now) == 'Today' ? timeLabel(d) : chatDay(d, now);

/// Someone has to do something now: a yes, an answer, a plan, or read what
/// came in.
bool needsMe(Json o) => o.s('role') == 'creator'
    ? o.i('unread') > 0 ||
          isWaitingOrder(o) ||
          (isOpenOrder(o) &&
              (o.s('kind') != 'call' || o.m('call').s('meetingUrl').isEmpty))
    : o.i('unread') > 0 ||
          o.s('status') == 'pending_payment' ||
          (isOpenOrder(o) &&
              o.m('fileAsk')['open'] == true &&
              o.m('fileAsk').i('sent') == 0);
