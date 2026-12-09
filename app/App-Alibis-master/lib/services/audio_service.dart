// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'dart:io';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:intl/intl.dart';
import 'package:flutter/foundation.dart';

class AudioService {
  final AudioRecorder _recorder = AudioRecorder();

  Future<bool> startRecording() async {
    try {
      if (await _recorder.hasPermission()) {
        final directory = await getApplicationDocumentsDirectory();
        final audioDir = Directory('${directory.path}/videos');
        
        if (!await audioDir.exists()) {
          await audioDir.create(recursive: true);
        }

        final String timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
        final String fileName = 'ALIBIS_AUDIO_$timestamp.m4a';
        final String path = p.join(audioDir.path, fileName);

        final config = RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 128000,
          sampleRate: 44100,
        );

        await _recorder.start(config, path: path);
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Erro ao iniciar gravação de áudio: $e');
      return false;
    }
  }

  Future<String?> stopRecording() async {
    try {
      final path = await _recorder.stop();
      return path;
    } catch (e) {
      debugPrint('Erro ao parar gravação de áudio: $e');
      return null;
    }
  }

  Future<bool> isRecording() async {
    return await _recorder.isRecording();
  }

  Future<void> dispose() async {
    await _recorder.dispose();
  }

  Future<List<FileSystemEntity>> getLocalAudios() async {
    try {
      final directory = await getApplicationDocumentsDirectory();
      final audioDir = Directory('${directory.path}/videos');
      
      if (!await audioDir.exists()) return [];

      final List<FileSystemEntity> files = audioDir.listSync();
      final audioFiles = files.where((file) => file.path.endsWith('.m4a')).toList();

      audioFiles.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
      
      return audioFiles;
    } catch (e) {
      debugPrint('Erro ao listar áudios: $e');
      return [];
    }
  }
}
