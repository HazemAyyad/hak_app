import 'package:flutter/material.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

/// Color only quotations marked by the provider or Quran quotation brackets.
/// The original source HTML remains untouched in the content cache.
TextSpan quranTafsirSpan(String originalHtml, TextStyle style, Color accent) {
  final document = html.parseFragment(originalHtml);
  final quoteStyle = TextStyle(color: accent, fontFamily: 'AmiriQuran');
  List<InlineSpan> walk(dom.Node node, [bool quotation = false]) {
    if (node is dom.Text) {
      if (quotation) return [TextSpan(text: node.text, style: quoteStyle)];
      final spans = <InlineSpan>[];
      final matches = RegExp(r'﴿[^﴾]+﴾|\{[^{}]+\}');
      var start = 0;
      for (final match in matches.allMatches(node.text)) {
        if (match.start > start) {
          spans.add(TextSpan(text: node.text.substring(start, match.start)));
        }
        spans.add(TextSpan(text: match.group(0), style: quoteStyle));
        start = match.end;
      }
      if (start < node.text.length) {
        spans.add(TextSpan(text: node.text.substring(start)));
      }
      return spans;
    }
    if (node is dom.Element) {
      if (['script', 'style'].contains(node.localName)) return [];
      if (node.localName == 'br') return [const TextSpan(text: '\n')];
      quotation |=
          node.classes.any(
            (name) => ['quran', 'quran-text', 'ayah', 'verse'].contains(name),
          ) ||
          node.attributes['data-type'] == 'quran' ||
          node.attributes.containsKey('data-verse');
    }
    final children = [
      for (final child in node.nodes) ...walk(child, quotation),
    ];
    if (node is dom.Element &&
        ['p', 'div', 'h2', 'h3'].contains(node.localName)) {
      children.add(const TextSpan(text: '\n\n'));
    }
    return children;
  }

  return TextSpan(style: style, children: walk(document));
}
