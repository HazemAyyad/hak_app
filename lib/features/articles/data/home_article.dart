import 'dart:convert';
import 'package:flutter/services.dart';

class HomeArticle {
  const HomeArticle({
    required this.id,
    required this.title,
    required this.summary,
    required this.body,
    required this.author,
    required this.category,
    required this.kind,
    required this.image,
    required this.isDemo,
    this.imageUrl,
    this.source,
    this.sourceUrl,
  });

  final String id, title, summary, body, author, category, kind, image;
  final String? imageUrl, source, sourceUrl;
  final bool isDemo;

  String get asset => switch (image) {
    'lantern' => 'assets/home/lantern.webp',
    'reading' => 'assets/home/reading.webp',
    'dawn' => 'assets/home/dawn.webp',
    _ => 'assets/home/header_dark.webp',
  };

  static List<HomeArticle> parse(Object? raw) {
    final ids = <String>{};
    final result = <HomeArticle>[];
    for (final row in List<Map<String, dynamic>>.from(raw as List? ?? [])) {
      for (final key in [
        'id',
        'title',
        'summary',
        'body',
        'author',
        'category',
      ]) {
        if (row[key] is! String || (row[key] as String).trim().isEmpty) {
          throw const FormatException('Invalid article content');
        }
      }
      if (!ids.add(row['id'] as String) ||
          !['article', 'information'].contains(row['kind']) ||
          !['mosque', 'lantern', 'reading', 'dawn'].contains(row['image']) ||
          row['published'] is! bool ||
          row['is_demo'] is! bool) {
        throw const FormatException('Invalid article metadata');
      }
      for (final key in ['image_url', 'source_url']) {
        final value = row[key];
        if (value == null || value == '') continue;
        final uri = value is String ? Uri.tryParse(value) : null;
        if (uri == null ||
            uri.scheme != 'https' ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty) {
          throw const FormatException('Invalid article URL');
        }
      }
      if (row['published'] != true) continue;
      result.add(
        HomeArticle(
          id: row['id'] as String,
          title: row['title'] as String,
          summary: row['summary'] as String,
          body: row['body'] as String,
          author: row['author'] as String,
          category: row['category'] as String,
          kind: row['kind'] as String,
          image: row['image'] as String,
          imageUrl: row['image_url'] as String?,
          source: row['source'] as String?,
          sourceUrl: row['source_url'] as String?,
          isDemo: row['is_demo'] as bool,
        ),
      );
    }
    return List.unmodifiable(result);
  }

  static Future<List<HomeArticle>> loadBundled() async => parse(
    jsonDecode(await rootBundle.loadString('assets/home/articles.json')),
  );
}
