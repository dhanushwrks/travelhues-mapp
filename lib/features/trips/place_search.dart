import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/env.dart';
import '../../core/theme.dart';
import '../studio/studio_providers.dart';

class PlaceSuggestion {
  const PlaceSuggestion({required this.id, required this.name, required this.detail});

  final String id;
  final String name;
  final String detail;
}

/// Google Places (New): region autocomplete, then coordinates and country.
class PlaceSearch {
  PlaceSearch({Dio? dio}) : _dio = dio ?? Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 12),
          receiveTimeout: const Duration(seconds: 12),
        ));

  final Dio _dio;

  Future<List<PlaceSuggestion>> suggest(String input, List<String> countries) async {
    final text = input.trim();
    if (text.length < 2 || AppEnv.googleMapsApiKey.isEmpty) return const [];
    final response = await _dio.post<Map<String, dynamic>>(
      'https://places.googleapis.com/v1/places:autocomplete',
      data: {
        'input': text,
        'includedPrimaryTypes': ['(regions)'],
        if (countries.isNotEmpty) 'includedRegionCodes': countries.take(15).toList(),
      },
      options: Options(headers: {
        'X-Goog-Api-Key': AppEnv.googleMapsApiKey,
        'X-Goog-FieldMask':
            'suggestions.placePrediction.placeId,suggestions.placePrediction.structuredFormat',
      }),
    );
    final suggestions = response.data?['suggestions'];
    if (suggestions is! List) return const [];
    return [
      for (final item in suggestions)
        if (item is Map && item['placePrediction'] is Map)
          _suggestion(item['placePrediction'] as Map),
    ].whereType<PlaceSuggestion>().toList();
  }

  Future<TripPlace> details(String placeId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      'https://places.googleapis.com/v1/places/$placeId',
      options: Options(headers: {
        'X-Goog-Api-Key': AppEnv.googleMapsApiKey,
        'X-Goog-FieldMask': 'displayName,location,addressComponents',
      }),
    );
    final data = response.data ?? const {};
    final name = ((data['displayName'] as Map?)?['text'] as String? ?? '').trim();
    final location = data['location'] as Map?;
    final lat = (location?['latitude'] as num?)?.toDouble();
    final lng = (location?['longitude'] as num?)?.toDouble();
    final country = _country(data['addressComponents']);
    if (name.isEmpty || lat == null || lng == null || country.length != 2) {
      throw StateError('That place has no city and country yet');
    }
    return TripPlace(name: name, country: country, lat: lat, lng: lng);
  }

  PlaceSuggestion? _suggestion(Map prediction) {
    final id = prediction['placeId'] as String? ?? '';
    final format = prediction['structuredFormat'] as Map?;
    final name = ((format?['mainText'] as Map?)?['text'] as String? ?? '').trim();
    final detail = ((format?['secondaryText'] as Map?)?['text'] as String? ?? '').trim();
    if (id.isEmpty || name.isEmpty) return null;
    return PlaceSuggestion(id: id, name: name, detail: detail);
  }

  String _country(Object? components) {
    if (components is! List) return '';
    for (final item in components) {
      if (item is! Map) continue;
      final types = item['types'];
      if (types is List && types.contains('country')) {
        return (item['shortText'] as String? ?? '').trim().toUpperCase();
      }
    }
    return '';
  }
}

final placeSearchProvider = Provider<PlaceSearch>((ref) => PlaceSearch());

/// One search box. Picking a row returns a place with coordinates.
class PlaceSearchField extends ConsumerStatefulWidget {
  const PlaceSearchField({
    super.key,
    required this.onPlace,
    this.onText,
    this.initialText = '',
    this.hint = 'Search a city or region',
  });

  final ValueChanged<TripPlace> onPlace;
  final ValueChanged<String>? onText;
  final String initialText;
  final String hint;

  @override
  ConsumerState<PlaceSearchField> createState() => _PlaceSearchFieldState();
}

class _PlaceSearchFieldState extends ConsumerState<PlaceSearchField> {
  late final TextEditingController _text = TextEditingController(text: widget.initialText);
  Timer? _timer;
  var _hits = const <PlaceSuggestion>[];
  var _searching = false;
  var _error = '';

  @override
  void dispose() {
    _timer?.cancel();
    _text.dispose();
    super.dispose();
  }

  List<String> get _countries {
    final items = ref.read(openCountriesProvider).value ?? const [];
    return items.map((item) => item.code.toUpperCase()).where((code) => code.length == 2).toList();
  }

  void _schedule(String value) {
    widget.onText?.call(value);
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 280), () => _search(value));
  }

  Future<void> _search(String value) async {
    if (value.trim().length < 2) {
      if (mounted) setState(() => _hits = const []);
      return;
    }
    setState(() {
      _searching = true;
      _error = '';
    });
    try {
      final hits = await ref.read(placeSearchProvider).suggest(value, _countries);
      if (!mounted || _text.text != value) return;
      setState(() => _hits = hits);
    } catch (_) {
      if (mounted) setState(() => _error = 'Place search is not available right now');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _pick(PlaceSuggestion hit) async {
    setState(() {
      _searching = true;
      _error = '';
    });
    try {
      final place = await ref.read(placeSearchProvider).details(hit.id);
      final open = _countries;
      if (open.isNotEmpty && !open.contains(place.country)) {
        setState(() => _error = 'Trips are not open in ${hit.detail.isEmpty ? place.country : hit.detail} yet');
        return;
      }
      _text.text = place.name;
      _hits = const [];
      widget.onPlace(place);
    } catch (_) {
      setState(() => _error = 'Could not use that place');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(openCountriesProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _text,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          style: Theme.of(context).textTheme.titleLarge,
          decoration: InputDecoration(
            hintText: widget.hint,
            filled: true,
            fillColor: ThColors.card,
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _searching
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : null,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
          ),
          onChanged: _schedule,
        ),
        if (_error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error, style: const TextStyle(color: ThColors.primary)),
          ),
        if (_hits.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Material(
              color: ThColors.card,
              borderRadius: BorderRadius.circular(18),
              child: Column(
                children: [
                  for (final hit in _hits)
                    ListTile(
                      title: Text(hit.name),
                      subtitle: hit.detail.isEmpty ? null : Text(hit.detail),
                      onTap: () => _pick(hit),
                    ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Suggestions by Google', style: TextStyle(color: ThColors.muted, fontSize: 11)),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
