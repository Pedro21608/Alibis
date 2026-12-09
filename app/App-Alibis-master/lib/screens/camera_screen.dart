// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/video_service.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  final VideoService _videoService = VideoService();
  CameraController? _controller;
  Future<void>? _controllerInitialization;
  List<CameraDescription> _cameras = [];
  int _cameraIndex = 0;
  int _cameraGeneration = 0;
  bool _isInitializing = false;
  bool _isRecording = false;
  bool _isSaving = false;
  bool _hasMicrophonePermission = false;
  bool _isAppResumed = true;
  String? _cameraError;
  Timer? _recordingTimer;
  Stopwatch? _recordingClock;
  Duration _recordingDuration = Duration.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initializeCamera());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _isAppResumed = true;
      if (_controller == null && !_isInitializing) {
        unawaited(_initializeCamera());
      }
    } else {
      _isAppResumed = false;
      if (_controller != null) unawaited(_releaseCamera());
    }
  }

  Future<void> _initializeCamera({int? cameraIndex}) async {
    if (_isInitializing) return;
    final generation = ++_cameraGeneration;
    if (mounted) {
      setState(() {
        _isInitializing = true;
        _cameraError = null;
      });
    }

    try {
      final cameraPermission = await Permission.camera.request();
      if (!cameraPermission.isGranted) {
        throw _CameraPermissionException(
          cameraPermission.isPermanentlyDenied
              ? 'A permissão da câmera está bloqueada. Habilite-a nas configurações do aplicativo.'
              : 'Permita o acesso à câmera para gravar vídeos.',
        );
      }
      if (generation != _cameraGeneration || !_isAppResumed) {
        _setInitializationFinished();
        return;
      }

      final microphonePermission = await Permission.microphone.request();
      _hasMicrophonePermission = microphonePermission.isGranted;
      if (generation != _cameraGeneration || !_isAppResumed) {
        _setInitializationFinished();
        return;
      }

      final cameras = await availableCameras();
      if (generation != _cameraGeneration || !_isAppResumed) {
        _setInitializationFinished();
        return;
      }
      if (cameras.isEmpty) {
        throw const _CameraPermissionException(
          'Nenhuma câmera foi encontrada neste dispositivo.',
        );
      }
      _cameras = cameras;

      final rearCameraIndex = cameras.indexWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
      );
      final selectedIndex =
          cameraIndex ?? (rearCameraIndex >= 0 ? rearCameraIndex : 0);
      _cameraIndex = selectedIndex.clamp(0, cameras.length - 1);
      await _openCamera(_cameraIndex, generation);
    } catch (error) {
      debugPrint('Erro ao preparar câmera: $error');
      if (mounted && generation == _cameraGeneration) {
        setState(() {
          _cameraError = error is _CameraPermissionException
              ? error.message
              : 'Não foi possível abrir a câmera. Tente novamente. ($error)';
          _isInitializing = false;
        });
      }
    }
  }

  void _setInitializationFinished() {
    if (mounted && _isInitializing) {
      setState(() => _isInitializing = false);
    }
  }

  Future<void> _openCamera(int index, int generation) async {
    final controller = CameraController(
      _cameras[index],
      ResolutionPreset.high,
      enableAudio: _hasMicrophonePermission,
    );
    _controller = controller;
    final initialization = controller.initialize();
    _controllerInitialization = initialization;

    try {
      await initialization;
      if (!mounted || generation != _cameraGeneration) return;
      setState(() {
        _isInitializing = false;
        _cameraError = null;
      });
    } catch (error) {
      debugPrint('Erro ao iniciar câmera: $error');
      if (identical(_controller, controller)) {
        _controller = null;
        await controller.dispose();
      }
      if (mounted && generation == _cameraGeneration) {
        setState(() {
          _isInitializing = false;
          _cameraError =
              'Não foi possível iniciar a câmera. Verifique as permissões e tente novamente.';
        });
      }
    } finally {
      if (identical(_controllerInitialization, initialization)) {
        _controllerInitialization = null;
      }
    }
  }

  Future<void> _switchCamera() async {
    if (_isInitializing || _isRecording || _isSaving || _cameras.length < 2) {
      return;
    }
    final nextIndex = (_cameraIndex + 1) % _cameras.length;
    await _releaseCamera();
    if (mounted) await _initializeCamera(cameraIndex: nextIndex);
  }

  Future<void> _releaseCamera() async {
    final controller = _controller;
    ++_cameraGeneration;
    if (controller == null) {
      if (mounted && _isInitializing) {
        setState(() => _isInitializing = false);
      }
      return;
    }

    final initialization = _controllerInitialization;
    if (initialization != null) {
      try {
        await initialization;
      } catch (_) {
        // Initialization errors are already displayed by _openCamera.
      }
    }

    if (identical(_controller, controller)) {
      if (controller.value.isRecordingVideo) {
        await _stopAndSave(controller, showFeedback: false);
      }
      _controller = null;
      await controller.dispose();
    }
    if (mounted) {
      setState(() {
        _isInitializing = false;
        _isRecording = false;
      });
    }
  }

  Future<void> _toggleRecording() async {
    final controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        _isInitializing ||
        _isSaving) {
      return;
    }

    if (_isRecording) {
      await _stopAndSave(controller);
      return;
    }

    try {
      await controller.startVideoRecording();
      if (!mounted) return;
      _recordingClock = Stopwatch()..start();
      _recordingTimer?.cancel();
      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _recordingClock == null) return;
        setState(() => _recordingDuration = _recordingClock!.elapsed);
      });
      setState(() {
        _isRecording = true;
        _recordingDuration = Duration.zero;
      });
    } catch (error) {
      debugPrint('Erro ao iniciar gravação: $error');
      _showMessage(
        'Não foi possível iniciar a gravação: $error',
        isError: true,
      );
    }
  }

  Future<void> _stopAndSave(
    CameraController controller, {
    bool showFeedback = true,
  }) async {
    _recordingTimer?.cancel();
    _recordingTimer = null;
    _recordingClock?.stop();
    if (mounted) {
      setState(() {
        _isRecording = false;
        _isSaving = true;
      });
    }

    try {
      final video = await controller.stopVideoRecording();
      final result = await _videoService.saveVideoLocally(video.path);
      if (showFeedback && mounted) {
        if (result.savedToGallery) {
          _showMessage('Prova salva na galeria do celular e no Alibis.');
        } else {
          _showMessage(
            'Vídeo guardado no Alibis, mas não foi possível copiá-lo para a galeria: ${result.galleryError ?? 'motivo não informado'}.',
            isError: true,
          );
        }
      }
    } catch (error) {
      debugPrint('Erro ao salvar gravação: $error');
      if (showFeedback && mounted) {
        _showMessage('Não foi possível salvar o vídeo: $error', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _recordingDuration = Duration.zero;
        });
      }
    }
  }

  Future<void> _disposeController(
    CameraController controller,
    Future<void>? initialization,
  ) async {
    if (initialization != null) {
      try {
        await initialization;
      } catch (_) {
        // Dispose still needs to run if initialization failed.
      }
    }
    try {
      if (controller.value.isRecordingVideo) {
        final video = await controller.stopVideoRecording();
        await _videoService.saveVideoLocally(video.path);
      }
    } catch (error) {
      debugPrint('Erro ao finalizar gravação ao fechar a câmera: $error');
    } finally {
      await controller.dispose();
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError
              ? Colors.red.shade800
              : Colors.green.shade700,
          duration: const Duration(seconds: 4),
        ),
      );
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours.toString().padLeft(2, '0');
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recordingTimer?.cancel();
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      unawaited(_disposeController(controller, _controllerInitialization));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final isCameraReady = controller != null && controller.value.isInitialized;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(
          'CÂMERA DE PROVAS',
          style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Inverter câmera',
            onPressed:
                _cameras.length > 1 &&
                    !_isInitializing &&
                    !_isRecording &&
                    !_isSaving
                ? _switchCamera
                : null,
            icon: const Icon(Icons.flip_camera_ios_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: ColoredBox(
                color: const Color(0xFF111111),
                child: isCameraReady
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          CameraPreview(controller),
                          Positioned(top: 16, left: 16, child: _buildStatus()),
                          if (_isRecording)
                            Positioned(
                              top: 16,
                              right: 16,
                              child: Text(
                                _formatDuration(_recordingDuration),
                                style: GoogleFonts.shareTech(
                                  color: Colors.white,
                                  fontSize: 20,
                                  shadows: const [
                                    Shadow(
                                      color: Colors.black87,
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      )
                    : _buildCameraState(),
              ),
            ),
          ),
          _buildControls(),
        ],
      ),
    );
  }

  Widget _buildCameraState() {
    if (_isInitializing) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 16),
            Text(
              'Preparando câmera...',
              style: TextStyle(color: Colors.white70),
            ),
          ],
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.videocam_off_outlined,
              color: Colors.white70,
              size: 48,
            ),
            const SizedBox(height: 16),
            Text(
              _cameraError ?? 'A câmera não está disponível.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => unawaited(_initializeCamera()),
              icon: const Icon(Icons.refresh),
              label: const Text('Tentar novamente'),
            ),
            if (_cameraError?.contains('configurações') ?? false)
              TextButton(
                onPressed: openAppSettings,
                child: const Text('Abrir configurações'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatus() {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _isRecording ? Colors.red.shade700 : Colors.black54,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _isRecording ? Icons.fiber_manual_record : Icons.videocam,
              color: Colors.white,
              size: 14,
            ),
            const SizedBox(width: 7),
            Text(
              _isRecording ? 'GRAVANDO' : 'PRONTA',
              style: GoogleFonts.inter(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControls() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!_hasMicrophonePermission)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'A gravação será feita sem áudio.',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            if (_isSaving)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    ),
                    SizedBox(width: 10),
                    Text(
                      'Salvando prova na galeria...',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            GestureDetector(
              onTap: _isInitializing || _isSaving ? null : _toggleRecording,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 4),
                ),
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: _isRecording ? 30 : 58,
                    height: _isRecording ? 30 : 58,
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(
                        _isRecording ? 7 : 30,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _isRecording ? 'TOQUE PARA FINALIZAR' : 'TOQUE PARA GRAVAR',
              style: GoogleFonts.inter(
                color: Colors.white70,
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CameraPermissionException implements Exception {
  const _CameraPermissionException(this.message);

  final String message;

  @override
  String toString() => message;
}
