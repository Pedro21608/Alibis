// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/audio_service.dart';
import 'dart:async';

class SilentAudioScreen extends StatefulWidget {
  const SilentAudioScreen({super.key});

  @override
  State<SilentAudioScreen> createState() => _SilentAudioScreenState();
}

class _SilentAudioScreenState extends State<SilentAudioScreen> {
  final AudioService _audioService = AudioService();
  bool _isRecording = false;
  bool _isDiscreteMode = true; // Inicia em modo discreto (tela preta)

  @override
  void initState() {
    super.initState();
    _startSilentRecording();
  }

  Future<void> _startSilentRecording() async {
    bool started = await _audioService.startRecording();
    if (started && mounted) {
      setState(() {
        _isRecording = true;
      });
    } else if (mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> _stopAndSave() async {
    final path = await _audioService.stopRecording();
    if (path != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Gravação salva.'),
          duration: Duration(seconds: 1),
        ),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    _audioService.isRecording().then((recording) {
      if (recording) {
        _audioService.stopRecording();
      }
      _audioService.dispose();
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onLongPress: () {
          setState(() {
            _isDiscreteMode = !_isDiscreteMode;
          });
        },
        onDoubleTap: _stopAndSave,
        child: Container(
          width: double.infinity,
          height: double.infinity,
          color: Colors.black,
          child: _isDiscreteMode 
            ? const SizedBox.expand() 
            : Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.mic, color: Colors.red, size: 40),
                    const SizedBox(height: 20),
                    Text(
                      'GRAVANDO...',
                      style: GoogleFonts.shareTech(color: Colors.red, fontSize: 18),
                    ),
                    const SizedBox(height: 40),
                    Text(
                      'Pressione duas vezes para parar\nSegure para ocultar',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(color: Colors.white24, fontSize: 10),
                    ),
                  ],
                ),
              ),
        ),
      ),
    );
  }
}
