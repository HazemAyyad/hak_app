import 'dart:convert';
import 'package:flutter/services.dart';
import 'religious_catalog.dart';

/// The small index supports searching without decoding every explanation.
/// Text and explanations are read in verified publisher batches of 20.
class SahihHadithRepository {
  SahihHadithRepository({AssetBundle? assets}) : assets = assets ?? rootBundle;
  final AssetBundle assets;
  static final instance = SahihHadithRepository();
  Future<Map<String, dynamic>>? _index;
  final Map<int, Future<List<ReligiousItem>>> _chunks = {};
  Future<Map<String, dynamic>> index() => _index ??= _readIndex();
  Future<Map<String, dynamic>> _readIndex() async {
    try {
      return jsonDecode(
            await assets.loadString('assets/religious/sahih/index.json'),
          )
          as Map<String, dynamic>;
    } catch (_) {
      _index = null;
      rethrow;
    }
  }

  Future<ReligiousItem> item(String id) async {
    final data = await index();
    final row = (data['items'] as List).cast<Map>().firstWhere(
      (r) => r['id'] == id,
    );
    final chunk = row['chunk'] as int;
    final items = await (_chunks[chunk] ??= _readChunk(chunk));
    return items.firstWhere((r) => r.id == id);
  }

  Future<List<ReligiousItem>> _readChunk(int chunk) async {
    try {
      final data =
          jsonDecode(
                await assets.loadString('assets/religious/sahih/$chunk.json'),
              )
              as Map;
      return [
        for (final row in data['items'] as List)
          ReligiousItem(Map<String, dynamic>.from(row as Map)),
      ];
    } catch (_) {
      _chunks.remove(chunk);
      rethrow;
    }
  }
}
