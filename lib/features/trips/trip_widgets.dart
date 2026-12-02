import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import 'trip_models.dart';

const _avatarColors = [
  Color(0xFF2F7D8C),
  Color(0xFFE0823D),
  Color(0xFF6A5ACD),
  Color(0xFF3E9B6B),
  Color(0xFFC2527A),
];

/// Round picture for a traveller, or their initial on a calm colour.
class TravellerAvatar extends StatelessWidget {
  const TravellerAvatar({super.key, required this.member, this.size = 40, this.ring = false});

  final TripMember member;
  final double size;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final color = _avatarColors[member.userId.hashCode.abs() % _avatarColors.length];
    final initial = Container(
      color: color,
      alignment: Alignment.center,
      child: Text(
        member.initial,
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.4),
      ),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: ring ? Border.all(color: ThColors.background, width: 2.5) : null,
      ),
      child: ClipOval(
        child: member.avatarUrl.isEmpty
            ? initial
            : CachedNetworkImage(
                imageUrl: mediaUrl(member.avatarUrl),
                fit: BoxFit.cover,
                placeholder: (_, _) => initial,
                errorWidget: (_, _, _) => initial,
              ),
      ),
    );
  }
}

/// Overlapping row of travellers.
class AvatarStack extends StatelessWidget {
  const AvatarStack({super.key, required this.members, this.size = 34});

  final List<TripMember> members;
  final double size;

  @override
  Widget build(BuildContext context) {
    final step = size * 0.68;
    return SizedBox(
      width: members.isEmpty ? 0 : size + step * (members.length - 1),
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < members.length; i++)
            Positioned(
              left: step * i,
              child: TravellerAvatar(member: members[i], size: size, ring: true),
            ),
        ],
      ),
    );
  }
}

class RoleChip extends StatelessWidget {
  const RoleChip(this.role, {super.key});

  final TripRole role;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (role) {
      TripRole.owner => (ThColors.foreground, Colors.white),
      TripRole.editor => (ThColors.primary.withValues(alpha: 0.12), ThColors.primary),
      TripRole.viewer => (ThColors.border, ThColors.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(
        role.label,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Card used for rows and summaries across the trip screens.
class TripCard extends StatelessWidget {
  const TripCard({super.key, required this.child, this.padding = const EdgeInsets.all(16)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: ThColors.card,
        borderRadius: BorderRadius.circular(22),
        boxShadow: ThShadows.soft,
      ),
      child: child,
    );
  }
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// `2026-12-20` → `20 Dec 2026`; `2026-12-20T06:30` → `20 Dec 2026, 6:30 AM`.
String formatWhen(String iso) {
  if (iso.isEmpty) return '';
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return iso;
  final date = '${parsed.day} ${_months[parsed.month - 1]} ${parsed.year}';
  if (!iso.contains('T')) return date;
  final hour = parsed.hour % 12 == 0 ? 12 : parsed.hour % 12;
  final minute = parsed.minute.toString().padLeft(2, '0');
  return '$date, $hour:$minute ${parsed.hour < 12 ? 'AM' : 'PM'}';
}

/// `2026-12-20` → `20 Dec`.
String formatDay(String iso) {
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return iso;
  return '${parsed.day} ${_months[parsed.month - 1]}';
}

String twoDigits(int n) => n.toString().padLeft(2, '0');

String isoDay(DateTime d) => '${d.year}-${twoDigits(d.month)}-${twoDigits(d.day)}';

String isoMoment(DateTime d, {required bool withTime}) =>
    withTime ? '${isoDay(d)}T${twoDigits(d.hour)}:${twoDigits(d.minute)}' : isoDay(d);

String fileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String initialCap(String value) => value.isEmpty ? value : '${value[0].toUpperCase()}${value.substring(1)}';

/// The signed-in traveller within a trip, matched by username.
TripMember? me(TripInfo info, String username) =>
    info.members.where((m) => m.username == username).firstOrNull;
