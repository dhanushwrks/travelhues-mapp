import 'dart:async';

import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_10y.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

import '../../core/private_box.dart';
import 'planner_models.dart';
import 'trip_mode.dart';

/// Reminders during a trip. The phone keeps and shows them itself, so they
/// come without a connection. Few on purpose: the morning, what is booked, and
/// closing the day.

class Reminder {
  const Reminder({
    required this.at,
    required this.title,
    required this.body,
    required this.route,
  });

  /// The moment, in UTC.
  final DateTime at;
  final String title;
  final String body;

  /// The page it opens.
  final String route;

  Map<String, dynamic> toJson() => {
    'at': at.toIso8601String(),
    'title': title,
    'body': body,
    'route': route,
  };
  factory Reminder.fromJson(Map<dynamic, dynamic> m) => Reminder(
    at: DateTime.parse('${m['at']}'),
    title: '${m['title']}',
    body: '${m['body']}',
    route: '${m['route']}',
  );
}

/// Countries with one time everywhere people go. Elsewhere the phone's own
/// time counts, and that is set again each time the app opens.
const _zones = {
  'Thailand': 'Asia/Bangkok',
  'Vietnam': 'Asia/Ho_Chi_Minh',
  'Cambodia': 'Asia/Phnom_Penh',
  'Laos': 'Asia/Vientiane',
  'Myanmar': 'Asia/Yangon',
  'Malaysia': 'Asia/Kuala_Lumpur',
  'Singapore': 'Asia/Singapore',
  'Bali': 'Asia/Makassar',
  'Philippines': 'Asia/Manila',
  'Japan': 'Asia/Tokyo',
  'Korea': 'Asia/Seoul',
  'Hong Kong': 'Asia/Hong_Kong',
  'Macao': 'Asia/Macau',
  'Taiwan': 'Asia/Taipei',
  'China': 'Asia/Shanghai',
  'Nepal': 'Asia/Kathmandu',
  'Bhutan': 'Asia/Thimphu',
  'Sri Lanka': 'Asia/Colombo',
  'Maldives': 'Indian/Maldives',
  'Mauritius': 'Indian/Mauritius',
  'India': 'Asia/Kolkata',
  'Kerala': 'Asia/Kolkata',
  'Andaman': 'Asia/Kolkata',
  'United Arab Emirates': 'Asia/Dubai',
  'Dubai': 'Asia/Dubai',
  'Abu Dhabi': 'Asia/Dubai',
  'Oman': 'Asia/Muscat',
  'Qatar': 'Asia/Qatar',
  'Turkey': 'Europe/Istanbul',
  'Georgia': 'Asia/Tbilisi',
  'Armenia': 'Asia/Yerevan',
  'Azerbaijan': 'Asia/Baku',
  'Kazakhstan': 'Asia/Almaty',
  'Uzbekistan': 'Asia/Tashkent',
  'Egypt': 'Africa/Cairo',
  'Kenya': 'Africa/Nairobi',
  'South Africa': 'Africa/Johannesburg',
  'United Kingdom': 'Europe/London',
  'Ireland': 'Europe/Dublin',
  'France': 'Europe/Paris',
  'Italy': 'Europe/Rome',
  'Germany': 'Europe/Berlin',
  'Netherlands': 'Europe/Amsterdam',
  'Belgium': 'Europe/Brussels',
  'Switzerland': 'Europe/Zurich',
  'Austria': 'Europe/Vienna',
  'Czechia': 'Europe/Prague',
  'Hungary': 'Europe/Budapest',
  'Greece': 'Europe/Athens',
  'Iceland': 'Atlantic/Reykjavik',
  'Norway': 'Europe/Oslo',
  'Sweden': 'Europe/Stockholm',
  'Denmark': 'Europe/Copenhagen',
  'Finland': 'Europe/Helsinki',
  'Fiji': 'Pacific/Fiji',
  'New Zealand': 'Pacific/Auckland',
};

bool _zonesReady = false;

/// The moment it is [minutes] past midnight on [date] in [country].
DateTime momentOf(String date, int minutes, String country) {
  final d = DateTime.parse(date);
  final zone = _zones[country];
  if (zone != null) {
    if (!_zonesReady) zones.initializeTimeZones();
    _zonesReady = true;
    try {
      final t = tz.TZDateTime(
        tz.getLocation(zone),
        d.year,
        d.month,
        d.day,
        minutes ~/ 60,
        minutes % 60,
      );
      return DateTime.fromMillisecondsSinceEpoch(
        t.millisecondsSinceEpoch,
        isUtc: true,
      );
    } catch (_) {
      // Not in the list: the phone's time.
    }
  }
  return DateTime(d.year, d.month, d.day, minutes ~/ 60, minutes % 60).toUtc();
}

/// iPhones hold 64 for the whole app.
const _most = 50;

/// What to remind them of on this trip after [now], soonest first.
List<Reminder> remindersFor(PlanView plan, DateTime now) {
  final trip = plan.summary;
  if (trip.flexible || trip.startedAt.isEmpty || trip.ended) return const [];
  final all = <Reminder>[];
  final today = '/trips/plan/${trip.id}/today';
  // A way home after midnight leaves from where the trip ended.
  final leaving = {
    for (final d in plan.days) d.leaves?.itemId: plan.countryOn(d),
  };
  for (final day in plan.days) {
    if (day.closed || DateTime.tryParse(day.date) == null) continue;
    // The first day begins where they live, and a night home ends there: on
    // their own time.
    final country = day.home || day.homeward ? '' : plan.countryOn(day);
    DateTime at(int minutes, {String? of}) =>
        momentOf(day.date, minutes, of ?? country);
    final open = [
      for (final i in day.items)
        if (i.kind != 'Note' && i.kind != 'Stay' && i.visit.isEmpty) i,
    ];
    final firstTime = open.map((i) => minutesOf(i.time)).nonNulls.firstOrNull;

    const morning = 7 * 60 + 30;
    if (open.isNotEmpty && (firstTime == null || firstTime > 8 * 60 + 30)) {
      final first = open.first;
      final more = open.length - 1;
      all.add(
        Reminder(
          at: at(morning),
          title: 'Day ${day.n}, ${day.where}',
          body: [
            'First up: ${first.title}${first.time.isEmpty ? '' : ', ${first.time}'}.',
            if (more > 0) '$more more after that.',
          ].join(' '),
          route: today,
        ),
      );
    }

    for (final i in open) {
      final time = minutesOf(i.time);
      if (time == null || !i.done) continue;
      final ride = i.ride;
      final starts = at(
        time,
        of: i.kind == 'Flight' && day.n == 1 ? '' : leaving[i.id] ?? country,
      );
      // Android may be up to an hour late, and that has to be early enough.
      final ahead = ride != null
          ? Duration(hours: ride.hoursBefore + 2)
          : i.kind == 'Flight'
          ? const Duration(hours: 5)
          : Duration(
              minutes: i.leg.isNotEmpty || i.kind == 'Commute' ? 150 : 120,
            );
      final way = day.hops
          .where((h) => h.to == i.id)
          .firstOrNull
          ?.options
          .firstOrNull;
      all.add(
        Reminder(
          at: starts.subtract(ahead),
          title: '${i.title}, ${i.time}',
          body: ride != null && ride.beThereBy.isNotEmpty
              ? 'Be at ${ride.name} airport by ${ride.beThereBy}. Your booking is in the app.'
              : way != null
              ? '${way.mode}, ${way.sub}'
              : 'Your booking is in the app.',
          route: today,
        ),
      );
    }

    if (day.homeward) continue;
    final lastTime = open.map((i) => minutesOf(i.time)).nonNulls.lastOrNull;
    all.add(
      Reminder(
        at: at((lastTime ?? 0) >= 19 * 60 + 30 ? 22 * 60 : 20 * 60 + 30),
        title: day.last ? 'How was your trip?' : 'How was day ${day.n}?',
        body: 'Tick what you saw, add a photo and keep a line about it.',
        route: '/trips/plan/${trip.id}/close/${day.n}',
      ),
    );
  }
  all.sort((a, b) => a.at.compareTo(b.at));
  return all.where((r) => r.at.isAfter(now.toUtc())).take(_most).toList();
}

/// What the phone does with them. Tests and the web have none.
class ReminderPhone {
  const ReminderPhone();
  bool get available => false;

  /// Asks the person, once. False: not allowed.
  Future<bool> allow() async => false;

  /// These, and no others.
  Future<void> set(List<Reminder> reminders) async {}

  /// The page of the reminder somebody tapped.
  Stream<String> get taps => const Stream.empty();
}

final reminderPhoneProvider = Provider<ReminderPhone>(
  (_) => const ReminderPhone(),
);

class LocalReminders extends ReminderPhone {
  final _plugin = FlutterLocalNotificationsPlugin();
  final _taps = StreamController<String>();
  Future<void>? _ready;

  @override
  bool get available => true;

  @override
  Stream<String> get taps {
    unawaited(_open().catchError((_) {}));
    return _taps.stream;
  }

  void _tapped(String? route) {
    if (route != null && route.startsWith('/trips/plan/')) _taps.add(route);
  }

  Future<void> _open() => _ready ??= () async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) => _tapped(r.payload),
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _tapped(launch!.notificationResponse?.payload);
    }
  }();

  @override
  Future<bool> allow() async {
    await _open();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    return await ios?.requestPermissions(alert: true, sound: true) ?? false;
  }

  @override
  Future<void> set(List<Reminder> reminders) async {
    await _open();
    await _plugin.cancelAll();
    for (final (n, r) in reminders.indexed) {
      if (!r.at.isAfter(DateTime.now())) continue;
      await _plugin.zonedSchedule(
        id: n + 1,
        scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
        title: r.title,
        body: r.body,
        payload: r.route,
        // Up to an hour late, which [remindersFor] counts on. Exact ones need
        // a permission people have to find in their settings.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'trip',
            'During your trip',
            channelDescription: 'The morning, your bookings, closing the day',
            importance: Importance.high,
            priority: Priority.high,
            color: const Color(0xFFCC413B),
            styleInformation: BigTextStyleInformation(r.body),
          ),
          iOS: const DarwinNotificationDetails(),
        ),
      );
    }
  }
}

/// Whether they want reminders on this phone. Null: not asked yet.
final remindersProvider = AsyncNotifierProvider<RemindersController, bool?>(
  RemindersController.new,
);

class RemindersController extends AsyncNotifier<bool?> {
  static const _file = 'reminders';

  /// By trip: two can be on at the same time.
  final _trips = <String, List<Reminder>>{};
  String _set = '';

  PrivateBox get _box => ref.read(privateBoxProvider);
  ReminderPhone get _phone => ref.read(reminderPhoneProvider);

  @override
  Future<bool?> build() async {
    final raw = await _box.readJson(_file);
    if (raw is! Map) return null;
    try {
      for (final e in (raw['trips'] as Map? ?? const {}).entries) {
        _trips.putIfAbsent(
          '${e.key}',
          () => [for (final r in e.value as List) Reminder.fromJson(r as Map)],
        );
      }
    } catch (_) {
      // Made again when the trip opens.
    }
    return raw['on'] as bool?;
  }

  Future<void> _save(bool? on) => _box.writeJson(_file, {
    'on': on,
    'trips': {
      for (final e in _trips.entries)
        e.key: [for (final r in e.value) r.toJson()],
    },
  });

  /// Goes with every change of a trip.
  Future<void> follow(PlanView plan) async {
    if (!_phone.available) return;
    try {
      final on = await future;
      if (!ref.mounted) return;
      final next = remindersFor(plan, ref.read(clockProvider)());
      if (next.isEmpty && !_trips.containsKey(plan.summary.id)) return;
      next.isEmpty
          ? _trips.remove(plan.summary.id)
          : _trips[plan.summary.id] = next;
      await _apply(on);
    } catch (_) {
      // Reminders are an extra: the trip itself goes on.
    }
  }

  Future<void> forget(String planId) async {
    if (_trips.remove(planId) != null) await _apply(await future);
  }

  Future<void> _apply(bool? on) async {
    final all = on == true
        ? ([for (final l in _trips.values) ...l]
            ..sort((a, b) => a.at.compareTo(b.at)))
        : const <Reminder>[];
    final sign = [for (final r in all) '${r.at} ${r.title} ${r.body}']
        .join('\n');
    if (sign == _set) return;
    _set = sign;
    await _save(on);
    await _phone.set(all.take(_most).toList());
  }

  /// False: the phone does not allow it.
  Future<bool> turn(bool on) async {
    if (on && !await _phone.allow()) return false;
    if (!ref.mounted) return false;
    state = AsyncData(on);
    await _save(on);
    if (!on) await _phone.set(const []);
    _set = '';
    if (on) await _apply(on);
    return true;
  }

  /// Signed out.
  Future<void> empty() async {
    _trips.clear();
    _set = '';
    state = const AsyncData(null);
    if (_phone.available) await _phone.set(const []);
  }
}
