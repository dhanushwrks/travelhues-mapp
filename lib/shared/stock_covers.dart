import '../core/api_client.dart';

const stockCoverIds = <String>[
  // Prefer IDs already used successfully by seeded Travelhues content.
  'photo-1544735716-392fe2489ffa',
  'photo-1596422846543-75c6fc197f07',
  'photo-1469854523086-cc02fe5d8800',
  'photo-1476514525535-07fb3b4ae5f1',
  'photo-1508009601955-d7d7aa50cc20',
  'photo-1528181304800-259b08848526',
  'photo-1552465011-bca4d1a0f2c5',
  'photo-1501785888041-af3ef285b470',
];

String stockCoverUrl(String seed, {int w = 1200, int h = 675}) {
  final index = seed.hashCode.abs() % stockCoverIds.length;
  final id = stockCoverIds[index];
  return 'https://images.unsplash.com/$id?auto=format&fit=crop&w=$w&q=80';
}

String stockCoverFallbackUrl(String seed) {
  final safe = seed.hashCode.abs();
  return 'https://picsum.photos/seed/th$safe/1200/675';
}

/// Prefer a working remote cover. Empty and broken `/media/...` paths
/// (common 404s in this environment) fall back to a stock travel photo.
String resolveCoverUrl(String coverUrl, {required String seed}) {
  final cover = coverUrl.trim();
  if (cover.isEmpty || cover.startsWith('/media/')) {
    return stockCoverUrl(seed);
  }
  final resolved = mediaUrl(cover);
  if (resolved.isEmpty) return stockCoverUrl(seed);
  return resolved;
}
