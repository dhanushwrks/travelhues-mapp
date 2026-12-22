import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../studio/studio_providers.dart';

class PlaceSuggestion {
  const PlaceSuggestion({required this.id, required this.name, required this.detail});

  final String id;
  final String name;
  final String detail;
}

/// Google place search through the Travelhues API: region suggestions, then
/// coordinates and country.
class PlaceSearch {
  PlaceSearch(this._dio);

  final Dio _dio;

  Future<List<PlaceSuggestion>> suggest(String input, List<String> countries) async {
    final text = input.trim();
    if (text.length < 2) return const [];
    final response = await _dio.get<List<dynamic>>(
      '/maps/places',
      queryParameters: {
        'input': text,
        if (countries.isNotEmpty) 'countries': countries.take(15).join(','),
      },
    );
    return [
      for (final item in (response.data ?? const []).whereType<Map>())
        PlaceSuggestion(
          id: item['id'] as String,
          name: item['name'] as String,
          detail: item['detail'] as String? ?? '',
        ),
    ];
  }

  Future<TripPlace> details(String placeId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/maps/places/${Uri.encodeComponent(placeId)}',
    );
    final data = response.data!;
    return TripPlace(
      name: data['name'] as String,
      country: data['country'] as String,
      lat: (data['lat'] as num).toDouble(),
      lng: (data['lng'] as num).toDouble(),
    );
  }
}

final placeSearchProvider = Provider<PlaceSearch>((ref) => PlaceSearch(ref.watch(dioProvider)));

/// One search box. Picking a row returns a place with coordinates.
class PlaceSearchField extends ConsumerStatefulWidget {
  const PlaceSearchField({
    super.key,
    required this.onPlace,
    this.onText,
    this.initialText = '',
    this.hint = 'Search a city or region',
    this.autofocus = true,
    this.onlyCountry = '',
  });

  final ValueChanged<TripPlace> onPlace;
  final ValueChanged<String>? onText;
  final String initialText;
  final String hint;
  final bool autofocus;

  /// Two-letter code: search and accept places in this country only.
  final String onlyCountry;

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
    final only = widget.onlyCountry.trim().toUpperCase();
    if (only.length == 2) return [only];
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
      final only = widget.onlyCountry.trim().toUpperCase();
      if (only.length == 2 && place.country.toUpperCase() != only) {
        final items = ref.read(openCountriesProvider).value ?? const [];
        final name = items.where((item) => item.code.toUpperCase() == only).firstOrNull?.name ?? only;
        setState(() => _error = 'Pick a place in $name');
        return;
      }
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
          autofocus: widget.autofocus,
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
