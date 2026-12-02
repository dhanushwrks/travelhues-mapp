/// Insert one ad after every N hue videos in the vertical feed.
const huesAdInterval = 3;

class ShortAd {
  const ShortAd({
    required this.id,
    required this.partnerName,
    required this.category,
    required this.headline,
    required this.ctaLabel,
    required this.ctaUrl,
    this.partnerAvatarUrl = '',
    this.body = '',
    this.imageUrl = '',
    this.videoUrl = '',
  });

  final String id;
  final String partnerName;
  final String partnerAvatarUrl;
  final String category;
  final String headline;
  final String body;
  final String imageUrl;
  final String videoUrl;
  final String ctaLabel;
  final String ctaUrl;

  /// Internal app path (e.g. `/login`) rather than an external website.
  bool get isInternal => ctaUrl.startsWith('/');

  static ShortAd? tryParse(Object? raw) {
    if (raw is! Map) return null;
    String str(String key) => (raw[key] as String?)?.trim() ?? '';

    final id = str('id');
    final sponsor = str('sponsor');
    final partnerName = str('partnerName').isNotEmpty ? str('partnerName') : sponsor;
    final headline = str('headline');
    final ctaUrl = resolveAdCtaUrl(str('ctaUrl'));
    final imageUrl = str('imageUrl');
    final videoUrl = str('videoUrl');
    if (id.isEmpty || headline.isEmpty || partnerName.isEmpty) return null;
    if (imageUrl.isEmpty && videoUrl.isEmpty) return null;

    return ShortAd(
      id: id,
      partnerName: partnerName,
      partnerAvatarUrl: str('partnerAvatarUrl'),
      category: str('category').isNotEmpty ? str('category') : 'Partner',
      headline: headline,
      body: str('body'),
      imageUrl: imageUrl,
      videoUrl: str('streamUrl').isNotEmpty ? str('streamUrl') : videoUrl,
      ctaLabel: str('ctaLabel').isNotEmpty ? str('ctaLabel') : 'Learn more',
      ctaUrl: ctaUrl,
    );
  }
}

String resolveAdCtaUrl(String raw) {
  final url = raw.trim();
  if (url.isEmpty) return '/';
  if (url.startsWith('/')) return url;
  if (RegExp(r'^https?://', caseSensitive: false).hasMatch(url)) return url;
  return 'https://$url';
}

String _photo(String id, {int w = 1080, int h = 1920}) =>
    'https://images.unsplash.com/$id?auto=format&fit=crop&w=$w&h=$h&q=80';

/// Used when the API has no ads configured (same set as the web app).
final defaultShortAds = <ShortAd>[
  ShortAd(
    id: 'seed-harbor-house',
    partnerName: 'Harbor House',
    partnerAvatarUrl: _photo('photo-1564501049412-61c2a3083791', w: 200, h: 200),
    category: 'Stay',
    headline: 'Rooms above the old town',
    body: 'Creator-picked boutique stays. Free cancel on most nights.',
    imageUrl: _photo('photo-1566073771259-6a8506099945'),
    ctaLabel: 'Book now',
    ctaUrl: 'https://example.com/harbor-house',
  ),
  ShortAd(
    id: 'seed-monsoon-market',
    partnerName: 'Monsoon Market',
    partnerAvatarUrl: _photo('photo-1486406146926-c627a92ad1ab', w: 200, h: 200),
    category: 'Shop',
    headline: 'Market finds in your carry-on',
    body: 'Handloom, spices, and gifts from the stalls creators film.',
    imageUrl: _photo('photo-1441986300917-6466bd6e608f'),
    ctaLabel: 'Shop now',
    ctaUrl: 'https://example.com/monsoon-market',
  ),
  ShortAd(
    id: 'seed-clay-pot',
    partnerName: 'Clay Pot Kitchen',
    partnerAvatarUrl: _photo('photo-1559339352-11d035aa65de', w: 200, h: 200),
    category: 'Food',
    headline: 'The table from the hue',
    body: 'Book the tasting menus tagged in creator finds.',
    imageUrl: _photo('photo-1414235077428-338989a2e8c0'),
    ctaLabel: 'Book now',
    ctaUrl: 'https://example.com/clay-pot',
  ),
  ShortAd(
    id: 'seed-trail-co',
    partnerName: 'Trail & Co',
    partnerAvatarUrl: _photo('photo-1521577352947-9bb58764a69f', w: 200, h: 200),
    category: 'Gear',
    headline: 'Pack for the next scroll',
    body: 'Day packs and trail shoes for humid cities and ridge walks.',
    imageUrl: _photo('photo-1553062407-98eeb64c6a62'),
    ctaLabel: 'Shop now',
    ctaUrl: 'https://example.com/trail-co',
  ),
  ShortAd(
    id: 'seed-sunrise-tours',
    partnerName: 'Sunrise Tours',
    partnerAvatarUrl: _photo('photo-1501785888041-caed747fb007', w: 200, h: 200),
    category: 'Experience',
    headline: 'Small groups, local guides',
    body: 'Half-day walks and boat rides tied to stories in your feed.',
    imageUrl: _photo('photo-1506905925346-21bda4d32df4'),
    ctaLabel: 'Book now',
    ctaUrl: 'https://example.com/sunrise-tours',
  ),
];
