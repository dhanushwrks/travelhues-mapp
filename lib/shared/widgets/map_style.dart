import 'dart:ui' show Color;

import '../hue/hue_kit.dart';

/// Travelhues colours for every map. The web app has the same list
/// (`quietMapStyle` in `src/components/maps.tsx`); change both together.
/// The dark one is only in the app.
String get mapStyle => Hue.dark ? _night : _day;

/// From this zoom on towns can be shown, see [mapStyleAt].
const townZoom = 16.5;

/// [mapStyle] for a map at [zoom]. In the light look Google lays a heavy grey
/// over towns around zoom 13.5 and 15.5, whatever colour they are given, so
/// they are hidden there. Closer they are back: the 3D houses are the same
/// layer.
String mapStyleAt(double zoom) => Hue.dark
    ? _night
    : zoom < townZoom
    ? _dayFar
    : _dayNear;

final _dayFar = _towns('"visibility":"off"');
final _dayNear = _towns('"color":"#e8e4dc"');

String _towns(String look) => _day.replaceFirst(
  '\n]',
  ',\n{"featureType":"landscape.man_made","elementType":"geometry.fill","stylers":[{$look}]}\n]',
);

/// The land of the map, for what covers it until it is drawn.
Color get mapGround => Color(Hue.dark ? 0xFF1B282E : 0xFFF0EEEA);

const _day = '''
[
{"elementType":"geometry","stylers":[{"color":"#f0eeea"}]},
{"elementType":"labels.icon","stylers":[{"visibility":"off"}]},
{"elementType":"labels.text.fill","stylers":[{"color":"#4d4c47"}]},
{"elementType":"labels.text.stroke","stylers":[{"color":"#f7f5f1"}]},
{"featureType":"administrative","elementType":"geometry","stylers":[{"visibility":"off"}]},
{"featureType":"administrative.country","elementType":"geometry.stroke","stylers":[{"visibility":"on"},{"color":"#d3cec3"}]},
{"featureType":"administrative.locality","elementType":"labels.text.fill","stylers":[{"color":"#191b18"}]},
{"featureType":"landscape.natural.terrain","elementType":"geometry","stylers":[{"color":"#e2e4d8"}]},
{"featureType":"poi","elementType":"labels","stylers":[{"visibility":"off"}]},
{"featureType":"poi","elementType":"geometry","stylers":[{"color":"#e4dfd6"}]},
{"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#cad6c0"}]},
{"featureType":"road","elementType":"geometry","stylers":[{"color":"#ffffff"}]},
{"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#ddd8cd"}]},
{"featureType":"road","elementType":"labels.text.fill","stylers":[{"color":"#7d776a"}]},
{"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#f7dcc8"}]},
{"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#e8c4ab"}]},
{"featureType":"transit","stylers":[{"visibility":"off"}]},
{"featureType":"water","elementType":"geometry","stylers":[{"color":"#a9cdc9"}]},
{"featureType":"water","elementType":"labels.text.fill","stylers":[{"color":"#3b6764"}]},
{"featureType":"water","elementType":"labels.text.stroke","stylers":[{"color":"#c2dcd9"}]}
]
''';

const _night = '''
[
{"elementType":"geometry","stylers":[{"color":"#1b282e"}]},
{"elementType":"labels.icon","stylers":[{"visibility":"off"}]},
{"elementType":"labels.text.fill","stylers":[{"color":"#b4c3c7"}]},
{"elementType":"labels.text.stroke","stylers":[{"color":"#152025"}]},
{"featureType":"administrative","elementType":"geometry","stylers":[{"visibility":"off"}]},
{"featureType":"administrative.country","elementType":"geometry.stroke","stylers":[{"visibility":"on"},{"color":"#4a5f67"}]},
{"featureType":"administrative.locality","elementType":"labels.text.fill","stylers":[{"color":"#e6eeee"}]},
{"featureType":"landscape.natural.terrain","elementType":"geometry","stylers":[{"color":"#1f2e32"}]},
{"featureType":"poi","elementType":"labels","stylers":[{"visibility":"off"}]},
{"featureType":"poi","elementType":"geometry","stylers":[{"color":"#22323a"}]},
{"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#1f3a33"}]},
{"featureType":"road","elementType":"geometry","stylers":[{"color":"#33464e"}]},
{"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#24343b"}]},
{"featureType":"road","elementType":"labels.text.fill","stylers":[{"color":"#94a7ad"}]},
{"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#5a4a40"}]},
{"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#3f342e"}]},
{"featureType":"transit","stylers":[{"visibility":"off"}]},
{"featureType":"water","elementType":"geometry","stylers":[{"color":"#10232c"}]},
{"featureType":"water","elementType":"labels.text.fill","stylers":[{"color":"#7fa7b0"}]},
{"featureType":"water","elementType":"labels.text.stroke","stylers":[{"color":"#10232c"}]}
]
''';
