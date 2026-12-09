// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'dart:io';
import 'dart:convert';
import 'dart:math';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

class EvidenceConversionService {
  Future<File> createThumbnail({
    required String url,
    required String evidenceId,
    bool isAvi = false,
  }) async {
    final directory = await getTemporaryDirectory();
    final safeId = sha1
        .convert(utf8.encode('random-frame-v4|$evidenceId|$url'))
        .toString();
    final thumbnail = File(path.join(directory.path, 'evidence_$safeId.jpg'));
    if (await _isUsableFile(thumbnail)) return thumbnail;
    if (await thumbnail.exists()) await thumbnail.delete();

    File? source;
    try {
      if (isAvi) {
        try {
          source = await convertAviToMp4(url: url, evidenceId: safeId);
        } catch (_) {
          // Some AVI codecs cannot be re-encoded but can still yield a frame.
          source = await _download(url, 'evidence_$safeId.avi');
        }
      } else {
        source = await _download(url, 'evidence_$safeId.source');
      }

      final durationSession = await FFprobeKit.getMediaInformation(source.path);
      final duration = double.tryParse(
        durationSession.getMediaInformation()?.getDuration() ?? '',
      );
      final random = Random();
      final maxSeconds = duration != null && duration.isFinite
          ? max(0.1, duration - 0.2)
          : 20.0;
      final minSeconds = maxSeconds > 2 ? 1.0 : 0.1;
      final seconds =
          minSeconds + random.nextDouble() * (maxSeconds - minSeconds);
      var session = await FFmpegKit.executeWithArguments([
        '-y',
        '-analyzeduration',
        '100M',
        '-probesize',
        '100M',
        '-i',
        source.path,
        '-ss',
        seconds.toStringAsFixed(3),
        '-frames:v',
        '1',
        '-f',
        'image2',
        '-update',
        '1',
        '-q:v',
        '3',
        thumbnail.path,
      ]);
      var returnCode = await session.getReturnCode();

      // Vídeos menores que o ponto escolhido usam o primeiro frame.
      if (!ReturnCode.isSuccess(returnCode) ||
          !await _isUsableFile(thumbnail)) {
        if (await thumbnail.exists()) await thumbnail.delete();
        session = await FFmpegKit.executeWithArguments([
          '-y',
          '-analyzeduration',
          '100M',
          '-probesize',
          '100M',
          '-i',
          source.path,
          '-ss',
          '0.1',
          '-frames:v',
          '1',
          '-f',
          'image2',
          '-update',
          '1',
          '-q:v',
          '3',
          thumbnail.path,
        ]);
        returnCode = await session.getReturnCode();
      }
      if (!ReturnCode.isSuccess(returnCode) ||
          !await _isUsableFile(thumbnail)) {
        throw Exception('Não foi possível gerar a miniatura.');
      }
      return thumbnail;
    } finally {
      if (source != null && !isAvi && await source.exists()) {
        await source.delete();
      }
    }
  }

  Future<File> convertAviToMp4({
    required String url,
    required String evidenceId,
  }) async {
    final directory = await getTemporaryDirectory();
    final input = File(path.join(directory.path, 'evidence_$evidenceId.avi'));
    final output = File(path.join(directory.path, 'evidence_$evidenceId.mp4'));

    if (!await _isUsableFile(output)) {
      if (await output.exists()) await output.delete();
      final downloaded = await _download(url, input.path);
      if (downloaded.path != input.path) {
        await downloaded.copy(input.path);
        await downloaded.delete();
      }

      final session = await FFmpegKit.executeWithArguments([
        '-y',
        '-i',
        input.path,
        '-c:v',
        'libx264',
        '-preset',
        'ultrafast',
        '-pix_fmt',
        'yuv420p',
        '-c:a',
        'aac',
        '-movflags',
        '+faststart',
        output.path,
      ]);
      final returnCode = await session.getReturnCode();
      if (!ReturnCode.isSuccess(returnCode) ||
          !await _isUsableFile(output)) {
        final logs = await session.getAllLogsAsString();
        throw Exception('Falha ao converter AVI: ${logs ?? 'codec incompatível'}');
      }
    }

    if (await input.exists()) {
      await input.delete();
    }
    return output;
  }

  Future<File> _download(String url, String filePath) async {
    final request = await HttpClient().getUrl(Uri.parse(url));
    final response = await request.close();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Não foi possível baixar a evidência (${response.statusCode}).',
      );
    }
    final file = File(filePath);
    await file.writeAsBytes(await response.fold<List<int>>(
      <int>[],
      (bytes, chunk) => bytes..addAll(chunk),
    ));
    return file;
  }

  Future<bool> _isUsableFile(File file) async {
    if (!await file.exists()) return false;
    return await file.length() > 1024;
  }
}
