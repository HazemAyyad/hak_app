import 'dart:typed_data';

enum QuranPageFont { original, dark, monochrome }

const _guidePaletteIndex = 14;
const _foregroundPaletteIndex = 0xFFFF;

/// Prepares the QCF V4 face for reading without its supplemental guide shapes.
/// Glyph outlines and the verified bundled font remain intact.
Uint8List quranFontAppearance(Uint8List source, QuranPageFont appearance) {
  final result = Uint8List.fromList(source);
  final data = ByteData.sublistView(result);
  final count = data.getUint16(4);
  int? head, locations, colorTableEntry;
  for (var i = 0; i < count; i++) {
    final entry = 12 + i * 16;
    final tag = data.getUint32(entry);
    final offset = data.getUint32(entry + 8);
    if (tag == 0x68656164) head = offset;
    if (tag == 0x6C6F6361) locations = offset;
    if (tag == 0x434F4C52) colorTableEntry = entry;
    if (appearance == QuranPageFont.dark && tag == 0x4350414C) {
      final palettes = data.getUint16(offset + 4);
      if (palettes < 2) {
        throw const FormatException('Missing dark Quran palette');
      }
      // QCF V4 supplies its dark colors as palette 1. Select it as default.
      data.setUint16(offset + 12, data.getUint16(offset + 14));
      final length = data.getUint32(entry + 12);
      data.setUint32(entry + 4, _checksum(result, offset, length));
    }
  }
  if (head == null || locations == null || colorTableEntry == null) {
    throw const FormatException('Missing Quran glyph outlines');
  }
  _prepareColorLayers(
    ByteData.sublistView(source),
    data,
    colorTableEntry,
    locations,
    head,
    monochrome: appearance == QuranPageFont.monochrome,
  );
  data.setUint32(head + 8, 0);
  data.setUint32(
    head + 8,
    (0xB1B0AFBA - _checksum(result, 0, result.length)) & 0xFFFFFFFF,
  );
  return result;
}

void _prepareColorLayers(
  ByteData source,
  ByteData data,
  int entry,
  int locations,
  int head, {
  required bool monochrome,
}) {
  final table = source.getUint32(entry + 8);
  final length = source.getUint32(entry + 12);
  if (source.getUint16(table) != 0) {
    throw const FormatException('Unsupported Quran glyph color table');
  }
  final bases = table + source.getUint32(table + 4);
  final layers = table + source.getUint32(table + 8);
  final baseCount = source.getUint16(table + 2);
  final originalLayerCount = source.getUint16(table + 12);
  final longLocations = source.getInt16(head + 50) == 1;
  int glyphOffset(int glyph) => longLocations
      ? source.getUint32(locations + glyph * 4)
      : source.getUint16(locations + glyph * 2) * 2;

  var keptBases = 0;
  var keptLayers = 0;
  for (var i = 0; i < baseCount; i++) {
    final record = bases + i * 6;
    final glyph = source.getUint16(record);
    // Removing a COLR record reveals the original monochrome outline.
    if (monochrome && glyphOffset(glyph) != glyphOffset(glyph + 1)) continue;

    final firstLayer = source.getUint16(record + 2);
    final layerCount = source.getUint16(record + 4);
    final keptFirstLayer = keptLayers;
    for (var layer = firstLayer; layer < firstLayer + layerCount; layer++) {
      final current = layers + layer * 4;
      final layerGlyph = source.getUint16(current);
      final paletteIndex = source.getUint16(current + 2);
      // Slot 14 also appears on standalone glyphs in the source font. Only
      // remove separate overlays on a word with other drawing layers.
      if (paletteIndex == _guidePaletteIndex &&
          layerCount > 1 &&
          layerGlyph != glyph) {
        continue;
      }
      if (keptLayers == originalLayerCount) {
        throw const FormatException('Invalid Quran glyph layers');
      }
      final destination = layers + keptLayers * 4;
      data.setUint16(destination, layerGlyph);
      // A few pause marks only have layers. Give them the text paint as ink.
      data.setUint16(
        destination + 2,
        monochrome ? _foregroundPaletteIndex : paletteIndex,
      );
      keptLayers++;
    }
    final destination = bases + keptBases * 6;
    data.setUint16(destination, glyph);
    data.setUint16(destination + 2, keptFirstLayer);
    data.setUint16(destination + 4, keptLayers - keptFirstLayer);
    keptBases++;
  }
  data.setUint16(table + 2, keptBases);
  data.setUint16(table + 12, keptLayers);
  data.setUint32(
    entry + 4,
    _checksum(data.buffer.asUint8List(), table, length),
  );
}

int _checksum(Uint8List bytes, int start, int length) {
  final data = ByteData.sublistView(bytes);
  var sum = 0;
  final alignedLength = length & ~3;
  for (var offset = 0; offset < alignedLength; offset += 4) {
    sum = (sum + data.getUint32(start + offset)) & 0xFFFFFFFF;
  }
  for (var i = alignedLength; i < length; i++) {
    sum =
        (sum + (bytes[start + i] << (24 - (i - alignedLength) * 8))) &
        0xFFFFFFFF;
  }
  return sum;
}
