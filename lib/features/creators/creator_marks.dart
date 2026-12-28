import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/models/person.dart';

/// Drawn by us, in one colour, so they sit well on light and dark.
const _instagram =
    '<svg viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2">'
    '<rect x="3" y="3" width="18" height="18" rx="5.2"/>'
    '<circle cx="12" cy="12" r="4.2"/>'
    '<circle cx="17.1" cy="6.9" r="1.2" fill="#000" stroke="none"/></svg>';
const _youtube =
    '<svg viewBox="0 0 24 24"><path fill="#000" fill-rule="evenodd" '
    'd="M5.5 4.8h13A4 4 0 0 1 22.5 8.8v6.4a4 4 0 0 1-4 4h-13a4 4 0 0 1-4-4V8.8a4 4 0 0 1 4-4z'
    'M10 8.6v6.8l5.8-3.4z"/></svg>';

String socialName(String platform) => switch (platform) {
  '' => 'Link',
  'youtube' => 'YouTube',
  'linkedin' => 'LinkedIn',
  final p => p[0].toUpperCase() + p.substring(1),
};

class SocialMark extends StatelessWidget {
  const SocialMark(this.platform, {super.key, this.size = 24, this.color});
  final String platform;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? Hue.ink;
    final svg = switch (platform) {
      'instagram' => _instagram,
      'youtube' => _youtube,
      _ => null,
    };
    return svg == null
        ? Icon(
            switch (platform) {
              'facebook' => Icons.facebook_rounded,
              'linkedin' => Icons.work_outline_rounded,
              'website' => Icons.language_rounded,
              _ => Icons.link_rounded,
            },
            size: size,
            color: ink,
          )
        : SvgPicture.string(
            svg,
            width: size,
            height: size,
            colorFilter: ColorFilter.mode(ink, BlendMode.srcIn),
          );
  }
}

/// Only the marks: everybody knows them, and there is room for all of them.
class SocialRow extends StatelessWidget {
  const SocialRow({super.key, required this.links, required this.onOpen});
  final List<SocialLink> links;
  final ValueChanged<SocialLink> onOpen;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 10,
    runSpacing: 10,
    children: [
      for (final link in links)
        Semantics(
          button: true,
          label: socialName(link.platform),
          excludeSemantics: true,
          child: Material(
            color: Hue.sand,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onOpen(link),
              child: SizedBox.square(
                dimension: 48,
                child: Center(child: SocialMark(link.platform)),
              ),
            ),
          ),
        ),
    ],
  );
}
