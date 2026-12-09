// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:intl/intl.dart';
import 'package:saver_gallery/saver_gallery.dart';

class VideoSaveResult {
  const VideoSaveResult({
    required this.localPath,
    required this.savedToGallery,
    this.galleryError,
  });

  final String localPath;
  final bool savedToGallery;
  final String? galleryError;
}

class VideoService {
  Future<VideoSaveResult> saveVideoLocally(String tempPath) async {
    final source = File(tempPath);
    if (!await source.exists() || await source.length() == 0) {
      throw FileSystemException(
        'O arquivo de vídeo está vazio ou não existe.',
        tempPath,
      );
    }

    final directory = await getApplicationDocumentsDirectory();
    final videoDir = Directory(p.join(directory.path, 'videos'));
    await videoDir.create(recursive: true);

    final timestamp = DateFormat('yyyyMMdd_HHmmss_SSS').format(DateTime.now());
    final extension = p.extension(tempPath).toLowerCase();
    final fileExtension = extension.isEmpty
        ? (Platform.isIOS ? '.mov' : '.mp4')
        : extension;
    final fileName = 'ALIBIS_$timestamp$fileExtension';
    final permanentPath = p.join(videoDir.path, fileName);

    try {
      await source.copy(permanentPath);
    } catch (e) {
      debugPrint('Erro ao guardar vídeo no armazenamento do Alibis: $e');
      rethrow;
    }

    String? galleryError;
    var savedToGallery = false;
    try {
      final hasPermission = await _requestGalleryPermission();
      if (!hasPermission) {
        galleryError = 'A permissão para salvar na galeria foi negada.';
      } else {
        final result = await SaverGallery.saveFile(
          filePath: permanentPath,
          fileName: fileName,
          androidRelativePath: 'Movies/Alibis',
          skipIfExists: false,
        );
        savedToGallery = result.isSuccess;
        galleryError = result.errorMessage;
      }
    } catch (e) {
      galleryError = e.toString();
    } finally {
      if (await source.exists()) await source.delete();
    }

    if (!savedToGallery) {
      debugPrint('Não foi possível salvar vídeo na galeria: $galleryError');
    }
    return VideoSaveResult(
      localPath: permanentPath,
      savedToGallery: savedToGallery,
      galleryError: galleryError,
    );
  }

  Future<bool> _requestGalleryPermission() async {
    if (Platform.isAndroid) {
      final androidInfo = await DeviceInfoPlugin().androidInfo;
      if (androidInfo.version.sdkInt < 29) {
        return Permission.storage.request().isGranted;
      }
      return true;
    }

    if (Platform.isIOS) {
      return Permission.photosAddOnly.request().isGranted;
    }

    return false;
  }

  Future<List<FileSystemEntity>> getLocalVideos() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final videoDir = Directory('${directory.path}/videos');

      if (!await videoDir.exists()) return [];

      final List<FileSystemEntity> files = videoDir.listSync();
      final videoFiles = files.where((file) {
        final path = file.path.toLowerCase();
        return path.endsWith('.mp4') ||
            path.endsWith('.mov') ||
            path.endsWith('.m4a');
      }).toList();

      videoFiles.sort(
        (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
      );

      return videoFiles;
    } catch (e) {
      debugPrint('Erro ao listar vídeos: $e');
      return [];
    }
  }

  Future<bool> deleteVideo(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Erro ao deletar vídeo: $e');
      return false;
    }
  }

  Future<void> deleteAllLocalVideos() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final videoDir = Directory('${directory.path}/videos');

      if (await videoDir.exists()) {
        final List<FileSystemEntity> files = videoDir.listSync();
        for (var file in files) {
          if (file is File &&
              (file.path.endsWith('.mp4') || file.path.endsWith('.mov'))) {
            await file.delete();
          }
        }
      }
    } catch (e) {
      debugPrint('Erro ao deletar todos os vídeos: $e');
      rethrow;
    }
  }
}
