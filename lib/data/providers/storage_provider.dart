import 'package:flutter/foundation.dart';

import '../../domain/models/album.dart';
import '../../domain/models/media_item.dart';

enum RepositoryVisibility { privateRepo, publicRepo }

@immutable
class StorageCapabilities {
  const StorageCapabilities({
    required this.providerId,
    required this.providerLabel,
    required this.canWrite,
    required this.isReadOnlyPreview,
    required this.maxFileSizeBytes,
    required this.supportsRangeRequests,
  });

  final String providerId;
  final String providerLabel;
  final bool canWrite;
  final bool isReadOnlyPreview;
  final int maxFileSizeBytes;
  final bool supportsRangeRequests;
}

@immutable
class RepositoryDescriptor {
  const RepositoryDescriptor({
    required this.id,
    required this.owner,
    required this.name,
    required this.defaultBranch,
    required this.visibility,
    required this.approxSizeBytes,
    this.hasLumesteadMetadata = false,
  });

  final String id;
  final String owner;
  final String name;
  final String defaultBranch;
  final RepositoryVisibility visibility;
  final int approxSizeBytes;
  final bool hasLumesteadMetadata;

  String get fullName => '$owner/$name';
  bool get isPublic => visibility == RepositoryVisibility.publicRepo;

  Map<String, dynamic> toJson() => {
    'id': id,
    'owner': owner,
    'name': name,
    'defaultBranch': defaultBranch,
    'visibility': visibility.name,
    'approxSizeBytes': approxSizeBytes,
    'hasLumesteadMetadata': hasLumesteadMetadata,
  };

  factory RepositoryDescriptor.fromJson(Map<String, dynamic> json) {
    final visStr = json['visibility'] as String? ?? 'privateRepo';
    return RepositoryDescriptor(
      id: json['id'] as String,
      owner: json['owner'] as String,
      name: json['name'] as String,
      defaultBranch: json['defaultBranch'] as String? ?? 'main',
      visibility: visStr == RepositoryVisibility.publicRepo.name
          ? RepositoryVisibility.publicRepo
          : RepositoryVisibility.privateRepo,
      approxSizeBytes: (json['approxSizeBytes'] as num?)?.toInt() ?? 0,
      hasLumesteadMetadata: json['hasLumesteadMetadata'] as bool? ?? false,
    );
  }
}

@immutable
class BranchDescriptor {
  const BranchDescriptor({
    required this.name,
    required this.headCommitSha,
    required this.isDefault,
  });

  final String name;
  final String headCommitSha;
  final bool isDefault;
}

@immutable
class RateLimitStatus {
  const RateLimitStatus({
    required this.limit,
    required this.remaining,
    this.resetAt,
    required this.updatedAt,
  });

  final int limit;
  final int remaining;
  final DateTime? resetAt;
  final DateTime updatedAt;
}

@immutable
class LibrarySnapshot {
  const LibrarySnapshot({
    required this.repository,
    required this.branch,
    required this.items,
    required this.albums,
    required this.syncedAt,
    this.hasLumesteadFolder = true,
    this.isFromOfflineCache = false,
    this.metadataRequiresNewerReader = false,
    this.minSupportedReader = 1,
    this.metadataWarnings = const [],
    this.placeholderFolders = const [],
  });

  final RepositoryDescriptor repository;
  final BranchDescriptor branch;
  final List<MediaItem> items;
  final List<Album> albums;
  final DateTime syncedAt;
  final bool hasLumesteadFolder;
  final bool isFromOfflineCache;
  final bool metadataRequiresNewerReader;
  final int minSupportedReader;
  final List<String> metadataWarnings;
  final List<String> placeholderFolders;
}

enum ThumbnailSize {
  grid256(256),
  card512(512),
  preview1600(1600);

  const ThumbnailSize(this.maxEdgePx);
  final int maxEdgePx;
}

@immutable
class UploadBatchEntry {
  const UploadBatchEntry({
    required this.targetPath,
    required this.bytes,
    this.thumbnailWebpBytes,
    this.width = 0,
    this.height = 0,
    this.capturedAt,
    this.isVideo = false,
  });

  final String targetPath;
  final Uint8List bytes;
  final Uint8List? thumbnailWebpBytes;
  final int width;
  final int height;
  final DateTime? capturedAt;
  final bool isVideo;
}

@immutable
class UploadCommitReceipt {
  const UploadCommitReceipt({
    required this.commitSha,
    required this.parentCommitSha,
    required this.uploadedItems,
  });

  final String commitSha;
  final String parentCommitSha;
  final List<MediaItem> uploadedItems;
}

@immutable
class DeleteCommitReceipt {
  const DeleteCommitReceipt({
    required this.commitSha,
    required this.parentCommitSha,
    required this.deletedItems,
  });

  final String commitSha;
  final String parentCommitSha;
  final List<MediaItem> deletedItems;
}

/// Abstract backend storage contract.
///
/// Rule A3: UI and view-models strictly depend on this interface. GitHub is the
/// first concrete implementation; future providers (Drive, Dropbox) implement
/// this contract without modifying gallery, album, or viewer logic.
abstract interface class StorageProvider {
  StorageCapabilities get capabilities;

  Future<List<RepositoryDescriptor>> listRepositories();

  Future<List<BranchDescriptor>> listBranches(RepositoryDescriptor repo);

  Future<LibrarySnapshot> loadLibrary({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    String mediaRootPath = '',
  });

  Future<Uint8List> fetchMediaBytes({
    required RepositoryDescriptor repo,
    required MediaItem item,
    ThumbnailSize? preferredSize,
  });

  Future<({Uri uri, Map<String, String> headers})?> resolveVideoPlaybackSource({
    required RepositoryDescriptor repo,
    required MediaItem item,
  });

  Future<void> setFavorite({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required MediaItem item,
    required bool isFavorite,
  });

  Future<Album> createAlbum({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required String name,
    String description = '',
    List<MediaItem> initialItems = const [],
  });

  Future<void> addToAlbum({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required String albumId,
    required List<MediaItem> items,
  });

  Future<UploadCommitReceipt> uploadBatch({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required List<UploadBatchEntry> entries,
    String? commitMessage,
    void Function(int completed, int total)? onProgress,
  });

  Future<MediaItem> renameItem({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required MediaItem item,
    required String newFileName,
  });

  Future<List<MediaItem>> moveItems({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required Map<MediaItem, String> destinationPathsByItem,
  });

  Future<String> createFolder({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required String folderPath,
  });

  Future<DeleteCommitReceipt> deleteItems({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required List<MediaItem> items,
  });

  Future<void> undoDeleteCommit({
    required RepositoryDescriptor repo,
    required BranchDescriptor branch,
    required DeleteCommitReceipt receipt,
  });
}
