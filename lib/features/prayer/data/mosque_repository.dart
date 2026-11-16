import 'package:dio/dio.dart';
import '../../quran/data/haq_api.dart';
import 'prayer_models.dart';

class NearbyMosque {
  const NearbyMosque(
    this.id,
    this.name,
    this.latitude,
    this.longitude,
    this.distance,
    this.attributions,
  );
  final String id, name;
  final double latitude, longitude, distance;
  final List<({String name, Uri? url})> attributions;
  Uri get mapUrl => Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': '$latitude,$longitude',
    'query_place_id': id,
  });

  // Let Maps resolve the live device location rather than using the saved
  // prayer city, which may be far from the person opening directions.
  Uri get directionsUrl => Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': '$latitude,$longitude',
    'destination_place_id': id,
  });
}

Uri nearbyMosquesMapUrl(PrayerLocation location) =>
    Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': 'mosques near ${location.latitude},${location.longitude}',
    });

List<NearbyMosque> parseMosques(
  Map<String, dynamic>? source,
  PrayerLocation location,
  int radius,
) {
  final places = source?['places'];
  if (places is! List) {
    throw const FormatException('Invalid mosque search response');
  }
  final seen = <String>{}, result = <NearbyMosque>[];
  for (final raw in places) {
    if (raw is! Map || raw['location'] is! Map || raw['displayName'] is! Map) {
      continue;
    }
    final center = raw['location'] as Map;
    final lat = center['latitude'];
    final lng = center['longitude'];
    final id = raw['id'];
    final name = (raw['displayName'] as Map)['text'];
    if (lat is! num ||
        lng is! num ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat.abs() > 90 ||
        lng.abs() > 180 ||
        id is! String ||
        id.isEmpty ||
        name is! String ||
        name.trim().isEmpty) {
      continue;
    }
    final distance = distanceMetres(
      location.latitude,
      location.longitude,
      lat.toDouble(),
      lng.toDouble(),
    );
    if (distance > radius || !seen.add(id)) continue;
    final attributions = <({String name, Uri? url})>[];
    if (raw['attributions'] case final List providers) {
      for (final provider in providers.whereType<Map>()) {
        if (provider['provider'] case final String label
            when label.isNotEmpty) {
          final url = Uri.tryParse('${provider['providerUri'] ?? ''}');
          attributions.add((
            name: label,
            url: url?.scheme == 'https' && url!.host.isNotEmpty ? url : null,
          ));
        }
      }
    }
    result.add(
      NearbyMosque(
        id,
        name,
        lat.toDouble(),
        lng.toDouble(),
        distance,
        attributions,
      ),
    );
  }
  result.sort((a, b) => a.distance.compareTo(b.distance));
  return result;
}

/// Searches the selected coordinates only after the user requests it.
class MosqueRepository {
  MosqueRepository({Dio? dio, DateTime Function()? clock})
    : dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
            ),
          ),
      clock = clock ?? DateTime.now;
  final Dio dio;
  final DateTime Function() clock;
  DateTime? _lastRequest;
  bool _busy = false;
  CancelToken? _cancel;
  bool _disposed = false;
  Future<List<NearbyMosque>> search(
    PrayerLocation location, {
    int radius = 3000,
    String language = 'ar',
  }) async {
    if (_disposed || _busy) throw StateError('Search unavailable');
    if (radius < 500 || radius > 5000) throw ArgumentError('Invalid radius');
    if (_lastRequest != null &&
        clock().difference(_lastRequest!).inSeconds < 60) {
      throw StateError('انتظر دقيقة قبل طلب جديد');
    }
    _busy = true;
    _lastRequest = clock();
    _cancel = CancelToken();
    try {
      final response = await dio.post<Map<String, dynamic>>(
        '$haqApiBase/v2/mosques/nearby',
        data: {
          'latitude': location.latitude,
          'longitude': location.longitude,
          'radius': radius,
          'language': language,
        },
        options: Options(headers: {'Accept': 'application/json'}),
        cancelToken: _cancel,
      );
      return parseMosques(response.data, location, radius);
    } finally {
      _busy = false;
    }
  }

  void cancel() {
    _cancel?.cancel();
  }

  void dispose() {
    _disposed = true;
    cancel();
    dio.close(force: true);
  }
}
