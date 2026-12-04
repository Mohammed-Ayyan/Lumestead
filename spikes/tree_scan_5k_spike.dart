import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Phase 0 Spike: 5,000-entry Git tree scan + local Git blob SHA-1 duplicate detection.
void main() {
  const count = 5000;
  final swGen = Stopwatch()..start();

  // Simulate 5,000 remote tree entries returned by Git Trees API
  final remoteTree = <String, String>{};
  final samplePayloads = <Uint8List>[];
  for (var i = 0; i < count; i++) {
    final payload = Uint8List.fromList(
      utf8.encode('lumestead-synthetic-blob-$i-${i * 7}'),
    );
    final header = utf8.encode('blob ${payload.length}\u0000');
    final full = Uint8List(header.length + payload.length)
      ..setAll(0, header)
      ..setAll(header.length, payload);
    final sha = sha1.convert(full).toString();
    remoteTree['photos/${2020 + (i % 7)}/img_$i.jpg'] = sha;
    if (i < 500) {
      samplePayloads.add(payload);
    }
  }
  swGen.stop();

  final swIndex = Stopwatch()..start();
  final shaIndex = remoteTree.values.toSet();
  var mediaCount = 0;
  for (final path in remoteTree.keys) {
    if (path.endsWith('.jpg') || path.endsWith('.mp4')) {
      mediaCount++;
    }
  }
  swIndex.stop();

  final swDedup = Stopwatch()..start();
  var duplicatesFound = 0;
  for (final payload in samplePayloads) {
    final header = utf8.encode('blob ${payload.length}\u0000');
    final full = Uint8List(header.length + payload.length)
      ..setAll(0, header)
      ..setAll(header.length, payload);
    final sha = sha1.convert(full).toString();
    if (shaIndex.contains(sha)) {
      duplicatesFound++;
    }
  }
  swDedup.stop();

  // ignore: avoid_print
  print(
    '5k tree spike: entries=$mediaCount, build5kShasMs=${swGen.elapsedMilliseconds}, '
    'scanIndexMs=${swIndex.elapsedMilliseconds}, dedup500Ms=${swDedup.elapsedMilliseconds}, '
    'dupsMatched=$duplicatesFound',
  );
}
