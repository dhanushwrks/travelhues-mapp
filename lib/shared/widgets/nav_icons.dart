import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The icons of the bar at the bottom, drawn for it: one thin round line on a
/// 24-point square. The open page's icon is the same shape, lightly filled.
enum NavGlyph {
  home(
    'M4 10.6 12 4l8 6.6v7.2a2.2 2.2 0 0 1-2.2 2.2H6.2A2.2 2.2 0 0 1 4 17.8Z',
    'M9.6 16h4.8',
  ),
  discover(
    'M12 3.5a8.5 8.5 0 1 0 0 17 8.5 8.5 0 0 0 0-17Z',
    'm15.3 8.7-1.9 4.7-4.7 1.9 1.9-4.7Z',
  ),
  trips(
    'M6.6 8h10.8A2.6 2.6 0 0 1 20 10.6v6.8a2.6 2.6 0 0 1-2.6 2.6H6.6A2.6 2.6 0 0 1 4 17.4v-6.8A2.6 2.6 0 0 1 6.6 8Z',
    'M9 8V6a2 2 0 0 1 2-2h2a2 2 0 0 1 2 2v2',
  ),
  me(
    'M12 4a3.8 3.8 0 1 0 0 7.6A3.8 3.8 0 0 0 12 4Z',
    'M4.8 20c.5-3.4 3.4-5.3 7.2-5.3s6.7 1.9 7.2 5.3',
  ),
  route(
    'M5.8 16a2.2 2.2 0 1 0 0 4.4 2.2 2.2 0 0 0 0-4.4ZM18.2 3.6a2.2 2.2 0 1 0 0 4.4 2.2 2.2 0 0 0 0-4.4Z',
    'M8 18.2h7.2a3.1 3.1 0 0 0 0-6.2H8.8a3.1 3.1 0 0 1 0-6.2H16',
  ),
  inbox(
    'M6.6 4.6h10.8A2.6 2.6 0 0 1 20 7.2v6.6a2.6 2.6 0 0 1-2.6 2.6h-5.2L8 20v-3.6H6.6A2.6 2.6 0 0 1 4 13.8V7.2a2.6 2.6 0 0 1 2.6-2.6Z',
    'M8.4 9h7.2M8.4 12.2h4.6',
  ),
  shop(
    'M5.7 8.5h12.6l.9 9.1a2.2 2.2 0 0 1-2.2 2.4H7a2.2 2.2 0 0 1-2.2-2.4Z',
    'M8.8 11V7.2a3.2 3.2 0 0 1 6.4 0V11',
  ),
  earn(
    'M6.4 6h11.2A2.6 2.6 0 0 1 20.2 8.6v6.8a2.6 2.6 0 0 1-2.6 2.6H6.4a2.6 2.6 0 0 1-2.6-2.6V8.6A2.6 2.6 0 0 1 6.4 6Z',
    'M20.2 10h-4a2 2 0 0 0 0 4h4',
  ),
  plan(
    'M6.6 5.5h10.8A2.6 2.6 0 0 1 20 8.1v9.3a2.6 2.6 0 0 1-2.6 2.6H6.6A2.6 2.6 0 0 1 4 17.4V8.1a2.6 2.6 0 0 1 2.6-2.6Z',
    'M4 10.2h16M8.5 3.8v3.4M15.5 3.8v3.4M8 14h4.5',
  ),
  ticket(
    'M5.8 6h12.4A1.8 1.8 0 0 1 20 7.8v2a2.2 2.2 0 0 0 0 4.4v2a1.8 1.8 0 0 1-1.8 1.8H5.8A1.8 1.8 0 0 1 4 16.2v-2a2.2 2.2 0 0 0 0-4.4v-2A1.8 1.8 0 0 1 5.8 6Z',
    'M14 9v1.2M14 13.8V15',
  ),
  checklist(
    'M7 4h10a2.4 2.4 0 0 1 2.4 2.4v11.2A2.4 2.4 0 0 1 17 20H7a2.4 2.4 0 0 1-2.4-2.4V6.4A2.4 2.4 0 0 1 7 4Z',
    'm8.6 12.2 2.4 2.4 4.6-5.2',
  ),
  sparkle(
    'M11 5.2c.7 4 2.2 5.6 6.2 6.3-4 .7-5.5 2.3-6.2 6.3-.7-4-2.2-5.6-6.2-6.3 4-.7 5.5-2.3 6.2-6.3Z',
    'M18.2 4v3.6M16.4 5.8H20M18.6 17v2.8M17.2 18.4H20',
  ),
  plus('', 'M12 5.5v13M5.5 12h13');

  const NavGlyph(this.shape, this.line);

  /// The part that fills.
  final String shape;
  final String line;
}

class NavIcon extends StatelessWidget {
  const NavIcon(
    this.glyph, {
    super.key,
    required this.color,
    this.filled = false,
    this.size = 25,
    this.stroke = 1.5,
  });
  final NavGlyph glyph;
  final Color color;
  final bool filled;
  final double size;
  final double stroke;

  @override
  Widget build(BuildContext context) => SvgPicture.string(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" '
    'stroke="#000" stroke-width="$stroke" stroke-linecap="round" '
    'stroke-linejoin="round">'
    '${glyph.shape.isEmpty ? '' : '<path d="${glyph.shape}" fill="#000" fill-opacity="${filled ? 0.16 : 0}"/>'}'
    '<path d="${glyph.line}"/></svg>',
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}
