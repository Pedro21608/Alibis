// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'package:cloud_firestore/cloud_firestore.dart';

class EvidenceVideo {
  final String id;
  final String url;
  final String? originalUrl;
  final String? displayName;
  final bool isAvi;
  final bool hasConvertedVideo;
  final DateTime? createdAt;
  final String status;
  final String conversionStatus;

  const EvidenceVideo({
    required this.id,
    required this.url,
    required this.originalUrl,
    required this.displayName,
    required this.isAvi,
    required this.hasConvertedVideo,
    required this.createdAt,
    required this.status,
    required this.conversionStatus,
  });

  factory EvidenceVideo.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    final rawCreatedAt =
        data['createdAt'] ?? data['created_at'] ?? data['timestamp'];

    final rawUrl = (data['video_url'] ?? data['videoUrl'] ?? '')
        .toString()
        .trim();
    final sourceFormat =
        (data['file_name'] ??
                data['filename'] ??
                data['mime_type'] ??
                data['content_type'] ??
                '')
            .toString()
            .toLowerCase();
    final convertedUrl = (data['converted_video_url'] ?? '').toString().trim();
    final isAvi =
        sourceFormat.contains('avi') ||
        rawUrl.toLowerCase().contains('.avi') ||
        data['is_avi'] == true;
    // AVI is converted locally by the player when no converted URL exists.
    var url = convertedUrl.isNotEmpty ? convertedUrl : rawUrl;
    if (url.length >= 2 &&
        ((url.startsWith('"') && url.endsWith('"')) ||
            (url.startsWith("'") && url.endsWith("'")))) {
      url = url.substring(1, url.length - 1).trim();
    }
    final rawDisplayName = (data['display_name'] ?? data['displayName'])
        ?.toString()
        .trim();
    final displayName = rawDisplayName == null || rawDisplayName.isEmpty
        ? null
        : rawDisplayName;

    return EvidenceVideo(
      id: document.id,
      url: url,
      originalUrl: rawUrl.isEmpty ? null : rawUrl,
      displayName: displayName,
      isAvi: isAvi,
      hasConvertedVideo: convertedUrl.isNotEmpty,
      createdAt: rawCreatedAt is Timestamp ? rawCreatedAt.toDate() : null,
      status: (data['status'] ?? 'enviado').toString(),
      conversionStatus: (data['conversion_status'] ?? 'ready').toString(),
    );
  }
}

class EvidenceService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Stream<List<EvidenceVideo>> watchVideos() {
    return _firestore.collection('evidencias').snapshots().map((snapshot) {
      final videos = snapshot.docs
          .map(EvidenceVideo.fromDocument)
          .where((evidence) => evidence.originalUrl != null)
          .toList();

      videos.sort((a, b) {
        if (a.createdAt == null && b.createdAt == null) return 0;
        if (a.createdAt == null) return 1;
        if (b.createdAt == null) return -1;
        return b.createdAt!.compareTo(a.createdAt!);
      });

      return videos;
    });
  }
}
