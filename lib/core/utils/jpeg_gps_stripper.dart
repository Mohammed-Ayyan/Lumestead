import 'dart:convert';
import 'dart:typed_data';

class JpegGpsStripResult {
  const JpegGpsStripResult({
    required this.bytes,
    required this.stripped,
    this.warning,
  });

  final Uint8List bytes;
  final bool stripped;
  final String? warning;
}

/// Lossless JPEG GPS metadata stripper.
///
/// Removes `GPSInfoIFDPointer` (`0x8825`) and zeroes its referenced GPS IFD +
/// XMP GPS tags directly inside APP1 segments without touching the compressed
/// `SOS..EOF` entropy-coded image stream or camera/date EXIF tags.
class JpegGpsStripper {
  const JpegGpsStripper._();

  static const int _gpsIfdPointerTag = 0x8825;

  static JpegGpsStripResult stripGpsMetadata(Uint8List input) {
    if (input.length < 4 || input[0] != 0xFF || input[1] != 0xD8) {
      return JpegGpsStripResult(
        bytes: input,
        stripped: false,
        warning: 'Lossless GPS EXIF stripping only supports JPEG files; non-JPEG metadata was left intact.',
      );
    }

    final out = Uint8List.fromList(input);
    var pos = 2;
    var strippedAny = false;

    while (pos + 4 <= out.length) {
      // Skip pad bytes if present.
      while (pos < out.length && out[pos] != 0xFF) {
        pos++;
      }
      while (pos + 1 < out.length && out[pos + 1] == 0xFF) {
        pos++;
      }
      if (pos + 2 > out.length) break;

      final marker = out[pos + 1];
      pos += 2;

      // Standalone markers without length.
      if (marker == 0x00 || (marker >= 0xD0 && marker <= 0xD9)) {
        if (marker == 0xD9) break; // EOI
        continue;
      }

      // Start of Scan: copy entropy stream to EOF verbatim.
      if (marker == 0xDA) {
        break;
      }

      if (pos + 2 > out.length) break;
      final segLen = (out[pos] << 8) | out[pos + 1];
      if (segLen < 2 || pos + segLen > out.length) break;

      final segDataStart = pos + 2;
      final segDataEnd = pos + segLen;

      if (marker == 0xE1) {
        if (_stripExifApp1(out, segDataStart, segDataEnd)) {
          strippedAny = true;
        } else if (_stripXmpApp1(out, segDataStart, segDataEnd)) {
          strippedAny = true;
        }
      }

      pos = segDataEnd;
    }

    return JpegGpsStripResult(bytes: out, stripped: strippedAny);
  }

  static bool _stripExifApp1(Uint8List buf, int start, int end) {
    // Expect 'Exif\0\0'
    if (end - start < 14) return false;
    if (buf[start] != 0x45 ||
        buf[start + 1] != 0x78 ||
        buf[start + 2] != 0x69 ||
        buf[start + 3] != 0x66 ||
        buf[start + 4] != 0x00 ||
        buf[start + 5] != 0x00) {
      return false;
    }

    final tiffStart = start + 6;
    if (tiffStart + 8 > end) return false;

    final bool littleEndian;
    if (buf[tiffStart] == 0x49 && buf[tiffStart + 1] == 0x49) {
      littleEndian = true;
    } else if (buf[tiffStart] == 0x4D && buf[tiffStart + 1] == 0x4D) {
      littleEndian = false;
    } else {
      return false;
    }

    int readU16(int off) => littleEndian
        ? (buf[off] | (buf[off + 1] << 8))
        : ((buf[off] << 8) | buf[off + 1]);

    int readU32(int off) => littleEndian
        ? (buf[off] |
              (buf[off + 1] << 8) |
              (buf[off + 2] << 16) |
              (buf[off + 3] << 24))
        : ((buf[off] << 24) |
              (buf[off + 1] << 16) |
              (buf[off + 2] << 8) |
              buf[off + 3]);

    void writeU16(int off, int val) {
      if (littleEndian) {
        buf[off] = val & 0xFF;
        buf[off + 1] = (val >> 8) & 0xFF;
      } else {
        buf[off] = (val >> 8) & 0xFF;
        buf[off + 1] = val & 0xFF;
      }
    }

    if (readU16(tiffStart + 2) != 0x002A) return false;
    final ifd0Rel = readU32(tiffStart + 4);
    final ifd0Abs = tiffStart + ifd0Rel;
    if (ifd0Abs + 2 > end) return false;

    final entryCount = readU16(ifd0Abs);
    final entriesStart = ifd0Abs + 2;
    if (entriesStart + entryCount * 12 > end) return false;

    var stripped = false;
    for (var i = 0; i < entryCount; i++) {
      final entryOff = entriesStart + i * 12;
      final tag = readU16(entryOff);
      if (tag != _gpsIfdPointerTag) continue;

      final gpsIfdRel = readU32(entryOff + 8);
      _zeroGpsIfd(buf, tiffStart, end, gpsIfdRel, readU16, readU32);

      // Remove entry in-place by shifting remaining entries left by 12 bytes
      // so every existing TIFF offset for ExifIFD/IFD1 stays intact.
      for (var j = i; j < entryCount - 1; j++) {
        final dst = entriesStart + j * 12;
        final src = dst + 12;
        for (var b = 0; b < 12; b++) {
          buf[dst + b] = buf[src + b];
        }
      }
      final tailOff = entriesStart + (entryCount - 1) * 12;
      for (var b = 0; b < 12; b++) {
        buf[tailOff + b] = 0;
      }
      writeU16(ifd0Abs, entryCount - 1);
      stripped = true;
      break;
    }

    return stripped;
  }

  static void _zeroGpsIfd(
    Uint8List buf,
    int tiffStart,
    int segEnd,
    int gpsIfdRel,
    int Function(int) readU16,
    int Function(int) readU32,
  ) {
    final gpsAbs = tiffStart + gpsIfdRel;
    if (gpsAbs < tiffStart || gpsAbs + 2 > segEnd) return;

    final count = readU16(gpsAbs);
    final entriesStart = gpsAbs + 2;
    if (entriesStart + count * 12 > segEnd) return;

    for (var i = 0; i < count; i++) {
      final entryOff = entriesStart + i * 12;
      final type = readU16(entryOff + 2);
      final valueCount = readU32(entryOff + 4);
      final typeSize = _tiffTypeSize(type);
      final byteLen = valueCount * typeSize;
      if (byteLen > 4) {
        final valRel = readU32(entryOff + 8);
        final valAbs = tiffStart + valRel;
        if (valAbs >= tiffStart && valAbs + byteLen <= segEnd) {
          for (var k = 0; k < byteLen; k++) {
            buf[valAbs + k] = 0;
          }
        }
      }
    }

    final clearEnd = (entriesStart + count * 12 + 4).clamp(tiffStart, segEnd);
    for (var k = gpsAbs; k < clearEnd; k++) {
      buf[k] = 0;
    }
  }

  static int _tiffTypeSize(int type) {
    return switch (type) {
      1 || 2 || 6 || 7 => 1, // BYTE, ASCII, SBYTE, UNDEFINED
      3 || 8 => 2, // SHORT, SSHORT
      4 || 9 || 11 => 4, // LONG, SLONG, FLOAT
      5 || 10 || 12 => 8, // RATIONAL, SRATIONAL, DOUBLE
      _ => 1,
    };
  }

  static bool _stripXmpApp1(Uint8List buf, int start, int end) {
    const header = 'http://ns.adobe.com/xap/1.0/\u0000';
    if (end - start <= header.length) return false;
    final prefix = latin1.decode(
      buf.sublist(start, start + header.length),
      allowInvalid: true,
    );
    if (prefix != header) return false;

    final xmpStart = start + header.length;
    var xml = latin1.decode(buf.sublist(xmpStart, end), allowInvalid: true);
    var changed = false;

    String blankMatches(RegExp pattern, String input) {
      return input.replaceAllMapped(pattern, (m) {
        changed = true;
        final full = m.group(0)!;
        final val = m.group(1)!;
        return full.replaceFirst(val, ' ' * val.length);
      });
    }

    xml = blankMatches(RegExp(r'exif:GPS[A-Za-z0-9_]*="([^"]*)"'), xml);
    xml = blankMatches(
      RegExp(r'<exif:GPS[A-Za-z0-9_]*>([^<]*)</exif:GPS[A-Za-z0-9_]*>'),
      xml,
    );

    if (!changed) return false;
    final encoded = latin1.encode(xml);
    if (encoded.length == end - xmpStart) {
      buf.setAll(xmpStart, encoded);
      return true;
    }
    return false;
  }
}
