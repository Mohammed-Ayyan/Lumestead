import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:exif/exif.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/core/security/media_validator.dart';
import 'package:lumestead/core/utils/jpeg_gps_stripper.dart';

Uint8List _buildSyntheticJpeg({required bool littleEndian}) {
  final bb = BytesBuilder();
  // SOI
  bb.add([0xFF, 0xD8]);

  // Build TIFF payload with Model ('LumesteadCam\0') at IFD0 + GPS IFD (GPSLatitudeRef 'N\0\0\0')
  final tiff = BytesBuilder();
  final modelBytes = utf8.encode('LumesteadCam\u0000'); // 13 bytes
  // IFD0 at offset 8: 2 entries -> 2 + 24 + 4 = 30 bytes -> ends at 38
  // Model data at 38 (13 bytes, ends 51, padded to 52)
  // GPS IFD at offset 52: 1 entry -> 2 + 12 + 4 = 18 bytes -> ends at 70
  void write16(BytesBuilder b, int v) {
    if (littleEndian) {
      b.add([v & 0xFF, (v >> 8) & 0xFF]);
    } else {
      b.add([(v >> 8) & 0xFF, v & 0xFF]);
    }
  }

  void write32(BytesBuilder b, int v) {
    if (littleEndian) {
      b.add([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF]);
    } else {
      b.add([(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF]);
    }
  }

  // TIFF Header (8 bytes)
  tiff.add(littleEndian ? [0x49, 0x49] : [0x4D, 0x4D]);
  write16(tiff, 0x002A);
  write32(tiff, 8);

  // IFD0: 2 entries
  write16(tiff, 2);
  // Entry 1: Model (0x0110), ASCII (2), count 13, offset 38
  write16(tiff, 0x0110);
  write16(tiff, 2);
  write32(tiff, modelBytes.length);
  write32(tiff, 38);
  // Entry 2: GPSInfoIFDPointer (0x8825), LONG (4), count 1, offset 52
  write16(tiff, 0x8825);
  write16(tiff, 4);
  write32(tiff, 1);
  write32(tiff, 52);
  // Next IFD = 0
  write32(tiff, 0);

  // Offset 38: model string + 1 byte pad
  tiff.add(modelBytes);
  tiff.add([0x00]);

  // Offset 52: GPS IFD: 1 entry (GPSLatitudeRef 0x0001, ASCII, count 2, inline 'N\0')
  write16(tiff, 1);
  write16(tiff, 0x0001);
  write16(tiff, 2);
  write32(tiff, 2);
  tiff.add([0x4E, 0x00, 0x00, 0x00]);
  write32(tiff, 0);

  final tiffBytes = tiff.toBytes();
  final app1Payload = BytesBuilder()
    ..add(utf8.encode('Exif\u0000\u0000'))
    ..add(tiffBytes);
  final app1Data = app1Payload.toBytes();
  final segLen = app1Data.length + 2;

  bb.add([0xFF, 0xE1, (segLen >> 8) & 0xFF, segLen & 0xFF]);
  bb.add(app1Data);

  // SOS + entropy-coded payload + EOI
  bb.add([0xFF, 0xDA, 0x00, 0x08, 0x01, 0x01, 0x00, 0x00, 0x3F, 0x00]);
  bb.add([0x12, 0x34, 0x56, 0x78, 0x9A, 0xBC, 0xFF, 0xD9]);
  return bb.toBytes();
}

void main() {
  for (final le in [true, false]) {
    test(
      'strips GPS IFD losslessly preserving camera tags & scan bytes (endian=${le ? 'II' : 'MM'})',
      () async {
        final input = _buildSyntheticJpeg(littleEndian: le);
        final beforeTags = await readExifFromBytes(input);
        expect(beforeTags.keys.any((k) => k.startsWith('GPS')), isTrue);
        expect(beforeTags['Image Model']?.printable, 'LumesteadCam');

        final res = JpegGpsStripper.stripGpsMetadata(input);
        expect(res.stripped, isTrue);
        expect(res.warning, isNull);

        final afterTags = await readExifFromBytes(res.bytes);
        expect(afterTags.keys.any((k) => k.startsWith('GPS')), isFalse);
        expect(afterTags['Image Model']?.printable, 'LumesteadCam');

        // Verify SOS..EOF entropy bytes are 100% bit-for-bit untouched
        final sosSeq = [0xFF, 0xDA, 0x00, 0x08];
        int findSos(Uint8List data) {
          for (var i = 0; i < data.length - 4; i++) {
            if (data[i] == sosSeq[0] &&
                data[i + 1] == sosSeq[1] &&
                data[i + 2] == sosSeq[2] &&
                data[i + 3] == sosSeq[3]) {
              return i;
            }
          }
          return -1;
        }

        final inSos = findSos(input);
        final outSos = findSos(res.bytes);
        expect(inSos, greaterThan(0));
        expect(res.bytes.sublist(outSos), equals(input.sublist(inSos)));
      },
    );
  }

  test('non-JPEG returns untouched bytes with warning', () {
    final png = Uint8List.fromList([
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
    ]);
    final res = JpegGpsStripper.stripGpsMetadata(png);
    expect(res.stripped, isFalse);
    expect(res.warning, isNotNull);
    expect(res.bytes, equals(png));
  });

  test('seed assets JPEG round-trip (if present)', () async {
    final dir = Directory('tools/seed_assets');
    if (!dir.existsSync()) return;
    final jpgs = dir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.jpg'));
    for (final jpg in jpgs) {
      final bytes = jpg.readAsBytesSync();
      final res = JpegGpsStripper.stripGpsMetadata(bytes);
      final after = await readExifFromBytes(res.bytes);
      expect(after.keys.any((k) => k.startsWith('GPS')), isFalse);
    }
  });

  test('MediaValidator hardens Windows reserved names, dots/spaces, NFC, collisions', () {
    expect(
      MediaValidator.normalizeRepoPath('photos/CON.jpg'),
      'photos/_CON.jpg',
    );
    expect(
      MediaValidator.normalizeRepoPath('photos/lpt1.png'),
      'photos/_lpt1.png',
    );
    expect(
      MediaValidator.normalizeRepoPath('photos/vacation .jpg '),
      'photos/vacation .jpg',
    );
    expect(
      MediaValidator.normalizeRepoPath('photos/trailing.dot. '),
      'photos/trailing.dot',
    );
    expect(
      MediaValidator.normalizeRepoPath('photos/cafe\u0301.jpg'),
      'photos/café.jpg',
    );
    expect(MediaValidator.normalizeRepoPath('photos/\u202Eevil.jpg'), isNull);
    expect(
      MediaValidator.resolveCollisionPath('photos/cat.jpg', {
        'photos/cat.jpg',
        'photos/cat (2).jpg',
      }),
      'photos/cat (3).jpg',
    );
  });
}
