import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Computes Git's canonical blob object SHA-1 (`sha1("blob <size>\0<bytes>")`)
/// and SHA-256 identity hash without touching remote endpoints.
class GitBlobHash {
  const GitBlobHash._();

  static String computeGitBlobSha1(Uint8List bytes) {
    final header = utf8.encode('blob ${bytes.length}\u0000');
    final combined = Uint8List(header.length + bytes.length)
      ..setAll(0, header)
      ..setAll(header.length, bytes);
    return sha1.convert(combined).toString();
  }

  static String computeSha256(Uint8List bytes) {
    return sha256.convert(bytes).toString();
  }
}
