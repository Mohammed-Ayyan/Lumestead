import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart' as share_pkg;

import '../../core/security/media_validator.dart';

class PickedMediaCandidate {
  const PickedMediaCandidate({
    required this.fileName,
    required this.sizeBytes,
    required this.readBytes,
    this.localPath,
  });

  final String fileName;
  final int sizeBytes;
  final Future<Uint8List> Function() readBytes;
  final String? localPath;
}

abstract interface class FileTransferAdapter {
  Future<List<PickedMediaCandidate>> pickMediaFiles();

  Future<PickedMediaCandidate?> candidateFromPath(String localPath);

  Future<bool> saveOriginalFile({
    required String suggestedFileName,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
  });

  Future<bool> shareMedia({
    required String fileName,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
    String? text,
  });
}

/// Cross-platform implementation backed by `file_selector` and `share_plus`.
class PlatformFileTransferAdapter implements FileTransferAdapter {
  const PlatformFileTransferAdapter();

  static const List<XTypeGroup> _mediaTypes = [
    XTypeGroup(
      label: 'Photos & Videos',
      extensions: [
        ...MediaValidator.allowedImageExtensions,
        ...MediaValidator.allowedVideoExtensions,
      ],
      uniformTypeIdentifiers: ['public.image', 'public.movie'],
    ),
  ];

  @override
  Future<List<PickedMediaCandidate>> pickMediaFiles() async {
    final files = await openFiles(acceptedTypeGroups: _mediaTypes);
    final out = <PickedMediaCandidate>[];
    for (final file in files) {
      final len = await file.length();
      out.add(
        PickedMediaCandidate(
          fileName: file.name,
          sizeBytes: len,
          localPath: file.path.isEmpty ? null : file.path,
          readBytes: file.readAsBytes,
        ),
      );
    }
    return out;
  }

  @override
  Future<PickedMediaCandidate?> candidateFromPath(String localPath) async {
    if (localPath.trim().isEmpty) return null;
    final xf = XFile(localPath);
    try {
      final len = await xf.length();
      return PickedMediaCandidate(
        fileName: xf.name,
        sizeBytes: len,
        localPath: localPath,
        readBytes: xf.readAsBytes,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> saveOriginalFile({
    required String suggestedFileName,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
  }) async {
    final xfile = XFile.fromData(
      bytes,
      name: suggestedFileName,
      mimeType: mimeType,
    );
    if (kIsWeb) {
      await xfile.saveTo(suggestedFileName);
      return true;
    }
    final loc = await getSaveLocation(suggestedName: suggestedFileName);
    if (loc == null) return false;
    await xfile.saveTo(loc.path);
    return true;
  }

  @override
  Future<bool> shareMedia({
    required String fileName,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
    String? text,
  }) async {
    final xfile = share_pkg.XFile.fromData(
      bytes,
      name: fileName,
      mimeType: mimeType,
    );
    final res = await share_pkg.SharePlus.instance.share(
      share_pkg.ShareParams(files: [xfile], text: text),
    );
    return res.status != share_pkg.ShareResultStatus.dismissed;
  }
}
