import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';

bool _goldenFontsLoaded = false;

/// Loads the real bundled Inter, NotoSansArabic, and MaterialIcons fonts for
/// golden tests so text metrics and glyphs match production builds.
Future<void> loadRealGoldenFonts() async {
  if (_goldenFontsLoaded) return;
  await initializeDateFormatting('en');
  await initializeDateFormatting('ar');

  Future<void> loadFamily(String family, List<String> paths) async {
    final loader = FontLoader(family);
    for (final path in paths) {
      final bytes = File(path).readAsBytesSync();
      loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  await loadFamily('Inter', const [
    'assets/fonts/Inter-Regular.ttf',
    'assets/fonts/Inter-Medium.ttf',
    'assets/fonts/Inter-SemiBold.ttf',
    'assets/fonts/Inter-Bold.ttf',
  ]);
  await loadFamily('NotoSansArabic', const [
    'assets/fonts/NotoSansArabic-Regular.ttf',
    'assets/fonts/NotoSansArabic-Medium.ttf',
    'assets/fonts/NotoSansArabic-SemiBold.ttf',
    'assets/fonts/NotoSansArabic-Bold.ttf',
  ]);

  final materialIconsFile = _findMaterialIconsFont();
  if (materialIconsFile != null) {
    final loader = FontLoader('MaterialIcons');
    final bytes = materialIconsFile.readAsBytesSync();
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    await loader.load();
  }
  _goldenFontsLoaded = true;
}

File? _findMaterialIconsFont() {
  final envRoot = Platform.environment['FLUTTER_ROOT'];
  if (envRoot != null && envRoot.isNotEmpty) {
    for (final candidate in [
      '$envRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
      '$envRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]) {
      final file = File(candidate);
      if (file.existsSync()) return file;
    }
  }
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    for (final rel in const [
      'artifacts/material_fonts/materialicons-regular.otf',
      'artifacts/material_fonts/MaterialIcons-Regular.otf',
      'bin/cache/artifacts/material_fonts/materialicons-regular.otf',
    ]) {
      final file = File('${dir.path}${Platform.pathSeparator}$rel');
      if (file.existsSync()) return file;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
}

/// Generates a deterministic in-memory PNG depicting a styled barbell graphic
/// on a brand-colored background so goldens never require network access.
Uint8List generateExerciseDemoPng({
  int width = 160,
  int height = 100,
}) {
  final raw = BytesBuilder(copy: false);
  for (var y = 0; y < height; y++) {
    raw.addByte(0); // PNG filter type 0 (None)
    for (var x = 0; x < width; x++) {
      final bgR = 30 + ((x * 24) ~/ width);
      final bgG = 64 + ((y * 36) ~/ height);
      final bgB = 175 + ((x * 45) ~/ width);

      final inBar = y >= 47 && y <= 53 && x >= 30 && x <= 130;
      final inLeftOuterPlate = y >= 30 && y <= 70 && x >= 34 && x <= 44;
      final inLeftInnerPlate = y >= 36 && y <= 64 && x >= 46 && x <= 53;
      final inRightOuterPlate = y >= 30 && y <= 70 && x >= 116 && x <= 126;
      final inRightInnerPlate = y >= 36 && y <= 64 && x >= 107 && x <= 114;

      if (inLeftOuterPlate || inRightOuterPlate) {
        raw.add(const [0xF9, 0x73, 0x16, 0xFF]);
      } else if (inLeftInnerPlate || inRightInnerPlate || inBar) {
        raw.add(const [0xF8, 0xFA, 0xFC, 0xFF]);
      } else {
        raw.add([bgR.clamp(0, 255), bgG.clamp(0, 255), bgB.clamp(0, 255), 0xFF]);
      }
    }
  }

  final compressed = zlib.encode(raw.toBytes());
  final out = BytesBuilder(copy: false);
  out.add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

  void addChunk(String type, List<int> data) {
    final len = ByteData(4)..setUint32(0, data.length);
    out.add(len.buffer.asUint8List());
    final typeBytes = type.codeUnits;
    out.add(typeBytes);
    out.add(data);
    final crcInput = Uint8List(typeBytes.length + data.length)
      ..setAll(0, typeBytes)
      ..setAll(typeBytes.length, data);
    final crc = _crc32(crcInput);
    final crcBytes = ByteData(4)..setUint32(0, crc);
    out.add(crcBytes.buffer.asUint8List());
  }

  final ihdr = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8)
    ..setUint8(9, 6)
    ..setUint8(10, 0)
    ..setUint8(11, 0)
    ..setUint8(12, 0);
  addChunk('IHDR', ihdr.buffer.asUint8List());
  addChunk('IDAT', compressed);
  addChunk('IEND', const []);
  return out.toBytes();
}

int _crc32(Uint8List bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      final mask = -(crc & 1);
      crc = (crc >>> 1) ^ (0xEDB88320 & mask);
    }
  }
  return (~crc) & 0xFFFFFFFF;
}
