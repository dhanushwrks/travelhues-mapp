import 'package:flutter_test/flutter_test.dart';
import 'package:travelhues_mapp/features/studio/studio_repository.dart';

void main() {
  group('StudioRepository.slugify', () {
    test('builds a readable slug with a unique time suffix', () {
      final a = StudioRepository.slugify('Jaipur Courtyards!', 'story');
      final b = StudioRepository.slugify('Jaipur Courtyards!', 'story');

      expect(a, startsWith('jaipur-courtyards-'));
      expect(b, startsWith('jaipur-courtyards-'));
      expect(a, isNot(equals(b)));
      expect(a.contains('!'), isFalse);
    });

    test('falls back to the prefix when the title is empty', () {
      final slug = StudioRepository.slugify('!!!', 'story');
      expect(slug, startsWith('story-'));
    });

    test('keeps the base under forty characters', () {
      final long = List.filled(20, 'bangkok').join(' ');
      final slug = StudioRepository.slugify(long, 'story');
      final base = slug.split('-').sublist(0, slug.split('-').length - 1).join('-');
      expect(base.length, lessThanOrEqualTo(40));
    });
  });

  group('seedSpotCatalog', () {
    test('covers the core find categories creators can pick', () {
      final slugs = seedSpotCatalog.map((item) => item.slug).toSet();
      expect(slugs, containsAll(['stay', 'food', 'activity', 'sightseeing', 'shop', 'rental']));
      for (final item in seedSpotCatalog) {
        expect(item.label, isNotEmpty);
        expect(item.kinds, isNotEmpty);
      }
    });
  });
}
