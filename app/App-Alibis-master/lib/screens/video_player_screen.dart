// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/evidence_conversion_service.dart';

class VideoPlayerScreen extends StatefulWidget {
  final String videoUrl;
  final String? title;
  final bool isAvi;

  const VideoPlayerScreen.network({
    super.key,
    required this.videoUrl,
    this.title,
    this.isAvi = false,
  });

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  // Mudamos o nome para forçar o reset do estado no Flutter
  VideoPlayerController? _vController;
  ChewieController? _chewieController;

  bool _hasError = false;
  String _errorMsg = "";
  bool _isAudio = false;
  bool _isPlaying = false;
  File? _convertedFile;

  @override
  void initState() {
    super.initState();
    final path = widget.videoUrl.toLowerCase();
    _isAudio = path.endsWith('.m4a') || path.contains('alibis_audio_');
    _initializePlayer();
  }

  Future<void> _initializePlayer() async {
    try {
      if (!mounted) return;

      if (widget.isAvi) {
        _convertedFile = await EvidenceConversionService().convertAviToMp4(
          url: widget.videoUrl,
          evidenceId: widget.title ?? DateTime.now().millisecondsSinceEpoch.toString(),
        );
      }

      final uri = Uri.tryParse(widget.videoUrl);
      if (!widget.isAvi && (uri == null || !uri.hasScheme || uri.host.isEmpty)) {
        throw Exception('O link da evidência não é válido.');
      }

      final controller = _convertedFile != null
          ? VideoPlayerController.file(_convertedFile!)
          : VideoPlayerController.networkUrl(uri!);
      // Atribuímos aqui apenas para garantir que o dispose funcione se falhar logo depois
      _vController = controller;

      controller.addListener(() {
        if (mounted) {
          setState(() {
            _isPlaying = controller.value.isPlaying;
            if (controller.value.hasError) {
              _hasError = true;
              _errorMsg =
                  controller.value.errorDescription ?? "Erro de reprodução";
            }
          });
        }
      });

      await controller.initialize().timeout(
        const Duration(seconds: 30),
        onTimeout: () =>
            throw Exception('O vídeo remoto demorou muito para responder.'),
      );

      if (controller.value.hasError) {
        throw Exception(
          controller.value.errorDescription ??
              'Não foi possível reproduzir o vídeo.',
        );
      }

      if (mounted) {
        setState(() {
          // Aqui o isInitialized do VideoPlayerController passará a ser true
          if (!_isAudio) {
            _chewieController = ChewieController(
              videoPlayerController: controller,
              autoPlay: true,
              looping: false,
              aspectRatio: controller.value.aspectRatio,
              errorBuilder: (context, errorMessage) => Center(
                child: Text(
                  errorMessage,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            );
          } else {
            controller.play();
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _hasError = true;
          _errorMsg = e.toString();
        });
      }
    }
  }

  @override
  void dispose() {
    _vController?.dispose();
    _chewieController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Só prossegue se o controlador existir E estiver inicializado
    final bool isReady =
        _vController != null && _vController!.value.isInitialized;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          widget.title ?? 'Vídeo',
          style: GoogleFonts.inter(fontSize: 12, color: Colors.white70),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Center(
        child: _hasError
            ? _buildErrorState()
            : isReady
            ? (_isAudio ? _buildAudioPlayer() : _buildVideoPlayer())
            : _buildLoadingState(),
      ),
    );
  }

  Widget _buildLoadingState() {
    return const Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        CircularProgressIndicator(color: Colors.blue, strokeWidth: 2),
        SizedBox(height: 20),
        Text(
          'Iniciando player...',
          style: TextStyle(color: Colors.white, fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildErrorState() {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 48),
          const SizedBox(height: 16),
          Text(
            'Erro no arquivo',
            style: GoogleFonts.inter(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _errorMsg,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(color: Colors.white54, fontSize: 11),
          ),
          const SizedBox(height: 24),
          TextButton(
            onPressed: () {
              setState(() {
                _hasError = false;
                _vController = null;
              });
              _initializePlayer();
            },
            child: const Text('Tentar novamente'),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoPlayer() {
    if (_chewieController == null) return const SizedBox();
    return AspectRatio(
      aspectRatio: _vController!.value.aspectRatio,
      child: Chewie(controller: _chewieController!),
    );
  }

  Widget _buildAudioPlayer() {
    final controller = _vController!;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Driver de áudio precisa do widget VideoPlayer ativo na árvore
        SizedBox(
          width: 1,
          height: 1,
          child: Opacity(opacity: 0.01, child: VideoPlayer(controller)),
        ),
        const Icon(Icons.mic, color: Colors.blue, size: 100),
        const SizedBox(height: 30),
        Text(
          'REPRODUZINDO ÁUDIO',
          style: GoogleFonts.shareTech(
            color: Colors.white,
            fontSize: 22,
            letterSpacing: 2,
          ),
        ),
        const SizedBox(height: 50),
        _buildProgressBar(controller),
        const SizedBox(height: 30),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              icon: const Icon(Icons.replay_10, color: Colors.white54),
              onPressed: () => controller.seekTo(
                controller.value.position - const Duration(seconds: 10),
              ),
            ),
            const SizedBox(width: 20),
            IconButton(
              iconSize: 72,
              icon: Icon(
                _isPlaying
                    ? Icons.pause_circle_filled
                    : Icons.play_circle_filled,
                color: Colors.white,
              ),
              onPressed: () =>
                  _isPlaying ? controller.pause() : controller.play(),
            ),
            const SizedBox(width: 20),
            IconButton(
              icon: const Icon(Icons.forward_10, color: Colors.white54),
              onPressed: () => controller.seekTo(
                controller.value.position + const Duration(seconds: 10),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildProgressBar(VideoPlayerController controller) {
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, VideoPlayerValue value, child) {
        final duration = value.duration.inMilliseconds.toDouble();
        final position = value.position.inMilliseconds.toDouble();
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            children: [
              Slider(
                activeColor: Colors.blue,
                inactiveColor: Colors.white24,
                value: position.clamp(0.0, duration > 0 ? duration : 0.0),
                max: duration > 0 ? duration : 1.0,
                onChanged: (val) =>
                    controller.seekTo(Duration(milliseconds: val.toInt())),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _formatDuration(value.position),
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  Text(
                    _formatDuration(value.duration),
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    return "${twoDigits(duration.inMinutes.remainder(60))}:${twoDigits(duration.inSeconds.remainder(60))}";
  }
}
