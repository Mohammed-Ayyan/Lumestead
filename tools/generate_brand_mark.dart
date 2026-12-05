import 'dart:io';
import 'dart:math';

import 'package:image/image.dart' as img;

/// Generates Lumestead's unified 1024x1024 brand mark & adaptive foreground
/// from a single deterministic geometric specification (Design System palette).
void main() {
  Directory('assets/branding').createSync(recursive: true);

  const svg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">
  <rect width="1024" height="1024" rx="224" fill="#17191B"/>
  <rect x="196" y="244" width="632" height="536" rx="84" fill="#202326" stroke="#F4F3EF" stroke-width="44"/>
  <circle cx="512" cy="512" r="158" fill="#17191B" stroke="#A8D8B9" stroke-width="44"/>
  <circle cx="512" cy="512" r="56" fill="#C9B8F0"/>
  <circle cx="716" cy="348" r="24" fill="#F4F3EF"/>
</svg>
''';
  File('assets/branding/lumestead_mark.svg').writeAsStringSync(svg);

  img.Image drawMark({required bool withBackground}) {
    final canvas = img.Image(width: 1024, height: 1024, numChannels: 4);
    final bg = img.ColorRgba8(0x17, 0x19, 0x1B, 0xFF);
    final surface = img.ColorRgba8(0x20, 0x23, 0x26, 0xFF);
    final ivory = img.ColorRgba8(0xF4, 0xF3, 0xEF, 0xFF);
    final sage = img.ColorRgba8(0xA8, 0xD8, 0xB9, 0xFF);
    final lavender = img.ColorRgba8(0xC9, 0xB8, 0xF0, 0xFF);

    if (withBackground) {
      img.fill(canvas, color: bg);
    }

    // Helper for anti-aliased rounded frame & rings
    double sdfRoundedBox(
      double px,
      double py,
      double cx,
      double cy,
      double hw,
      double hh,
      double r,
    ) {
      final qx = (px - cx).abs() - (hw - r);
      final qy = (py - cy).abs() - (hh - r);
      final out = sqrt(
        max(qx, 0.0) * max(qx, 0.0) + max(qy, 0.0) * max(qy, 0.0),
      );
      final inside = min(max(qx, qy), 0.0);
      return out + inside - r;
    }

    for (var y = 0; y < 1024; y++) {
      for (var x = 0; x < 1024; x++) {
        final fx = x + 0.5;
        final fy = y + 0.5;

        // Outer frame border & fill
        final dFrame = sdfRoundedBox(fx, fy, 512, 512, 316, 268, 84);
        final dInner = sdfRoundedBox(fx, fy, 512, 512, 272, 224, 52);

        if (dFrame <= 0 && dInner > 0) {
          canvas.setPixel(x, y, ivory);
          continue;
        }
        if (dInner <= 0) {
          if (withBackground) canvas.setPixel(x, y, surface);
        }

        final dist = sqrt((fx - 512) * (fx - 512) + (fy - 512) * (fy - 512));
        if (dist <= 180 && dist >= 136) {
          canvas.setPixel(x, y, sage);
          continue;
        }
        if (dist <= 56) {
          canvas.setPixel(x, y, lavender);
          continue;
        }

        final dotDist = sqrt((fx - 716) * (fx - 716) + (fy - 348) * (fy - 348));
        if (dotDist <= 24) {
          canvas.setPixel(x, y, ivory);
        }
      }
    }
    return canvas;
  }

  File('assets/branding/lumestead_icon.png')
      .writeAsBytesSync(img.encodePng(drawMark(withBackground: true)));
  File('assets/branding/lumestead_foreground.png')
      .writeAsBytesSync(img.encodePng(drawMark(withBackground: false)));

  stdout.writeln('Generated Lumestead branding icons under assets/branding/');
}
