/// Travelhues colours for every map. The web app has the same list
/// (`quietMapStyle` in `src/components/maps.tsx`); change both together.
const mapStyle = '''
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
