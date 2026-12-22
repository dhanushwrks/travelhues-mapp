/// Travelhues colours for every map. The web app has the same list
/// (`quietMapStyle` in `src/components/maps.tsx`); change both together.
const mapStyle = '''
[
{"elementType":"geometry","stylers":[{"color":"#f0ebe0"}]},
{"elementType":"labels.icon","stylers":[{"visibility":"off"}]},
{"elementType":"labels.text.fill","stylers":[{"color":"#4d4c47"}]},
{"elementType":"labels.text.stroke","stylers":[{"color":"#f7f4ec"}]},
{"featureType":"administrative","elementType":"geometry","stylers":[{"visibility":"off"}]},
{"featureType":"administrative.country","elementType":"geometry.stroke","stylers":[{"visibility":"on"},{"color":"#c9bfab"}]},
{"featureType":"administrative.locality","elementType":"labels.text.fill","stylers":[{"color":"#191b18"}]},
{"featureType":"landscape.natural.terrain","elementType":"geometry","stylers":[{"color":"#dfe3cd"}]},
{"featureType":"poi","elementType":"labels","stylers":[{"visibility":"off"}]},
{"featureType":"poi","elementType":"geometry","stylers":[{"color":"#e8e0d0"}]},
{"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#c9d8b8"}]},
{"featureType":"road","elementType":"geometry","stylers":[{"color":"#ffffff"}]},
{"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#e2d9c8"}]},
{"featureType":"road","elementType":"labels.text.fill","stylers":[{"color":"#7d776a"}]},
{"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#fbe3c4"}]},
{"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#eccfa6"}]},
{"featureType":"transit","stylers":[{"visibility":"off"}]},
{"featureType":"water","elementType":"geometry","stylers":[{"color":"#a9d0cf"}]},
{"featureType":"water","elementType":"labels.text.fill","stylers":[{"color":"#3f6f70"}]},
{"featureType":"water","elementType":"labels.text.stroke","stylers":[{"color":"#c3dfde"}]}
]
''';
