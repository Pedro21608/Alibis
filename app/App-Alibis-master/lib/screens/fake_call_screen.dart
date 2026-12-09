// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'dart:io';

class FakeCallScreen extends StatefulWidget {
  const FakeCallScreen({super.key});

  @override
  State<FakeCallScreen> createState() => _FakeCallScreenState();
}

class _FakeCallScreenState extends State<FakeCallScreen> {
  bool _isRinging = true;
  String _callerName = 'Mãe';
  Duration _callDuration = Duration.zero;
  Timer? _callTimer;
  bool _isMuted = false;
  bool _isSpeaker = false;
  String? _callerPhotoPath;

  @override
  void initState() {
    super.initState();
    _loadCallerName();
  }

  Future<void> _loadCallerName() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _callerName =
          preferences.getString('fake_call_caller_name')?.trim().isNotEmpty ==
              true
          ? preferences.getString('fake_call_caller_name')!.trim()
          : 'Mãe';
      _callerPhotoPath = preferences.getString('fake_call_caller_photo');
    });
  }

  @override
  void dispose() {
    _callTimer?.cancel();
    super.dispose();
  }

  void _acceptCall() {
    setState(() => _isRinging = false);
    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _callDuration += const Duration(seconds: 1));
      }
    });
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Widget _callerAvatar({required double radius}) {
    final hasPhoto =
        _callerPhotoPath != null &&
        _callerPhotoPath!.isNotEmpty &&
        File(_callerPhotoPath!).existsSync();
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFF263238),
      backgroundImage: hasPhoto ? FileImage(File(_callerPhotoPath!)) : null,
      child: !hasPhoto
          ? Icon(
              Icons.person,
              size: radius * 1.24,
              color: Colors.white.withValues(alpha: 0.7),
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111B21),
      body: _isRinging ? _buildIncomingCall() : _buildActiveCall(),
    );
  }

  Widget _buildIncomingCall() {
    return SafeArea(
      child: Stack(
        children: [
          Positioned(
            top: 28,
            left: 20,
            right: 20,
            child: Column(
              children: [
                const Text(
                  'WhatsApp Ligação',
                  style: TextStyle(color: Colors.white70, fontSize: 15),
                ),
                const SizedBox(height: 36),
                _callerAvatar(radius: 58),
                const SizedBox(height: 18),
                Text(
                  _callerName,
                  style: GoogleFonts.inter(
                    fontSize: 30,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Ligação de voz',
                  style: TextStyle(color: Colors.white70, fontSize: 16),
                ),
              ],
            ),
          ),
          Positioned(
            left: 38,
            right: 38,
            bottom: 54,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _whatsappCallAction(
                  Icons.call_end,
                  'Recusar',
                  const Color(0xFFFF4444),
                  () => Navigator.pop(context),
                ),
                _whatsappCallAction(
                  Icons.call,
                  'Aceitar',
                  const Color(0xFF25D366),
                  _acceptCall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveCall() {
    return SafeArea(
      child: Stack(
        children: [
          Positioned(
            top: 34,
            left: 20,
            right: 20,
            child: Column(
              children: [
                Text(
                  _callerName,
                  style: GoogleFonts.inter(
                    fontSize: 28,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _formatDuration(_callDuration),
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                ),
                const SizedBox(height: 42),
                _callerAvatar(radius: 58),
              ],
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 54,
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _smallAction(
                      _isMuted ? Icons.mic_off : Icons.mic,
                      'Mudo',
                      active: _isMuted,
                      onTap: () => setState(() => _isMuted = !_isMuted),
                    ),
                    _smallAction(
                      Icons.volume_up,
                      'Alto-falante',
                      active: _isSpeaker,
                      onTap: () => setState(() => _isSpeaker = !_isSpeaker),
                    ),
                    _smallAction(Icons.videocam, 'Vídeo'),
                  ],
                ),
                const SizedBox(height: 34),
                FloatingActionButton(
                  backgroundColor: const Color(0xFFFF4444),
                  onPressed: () => Navigator.pop(context),
                  child: const Icon(Icons.call_end, color: Colors.white),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _whatsappCallAction(
    IconData icon,
    String label,
    Color color,
    VoidCallback onTap,
  ) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.25),
                  blurRadius: 14,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 32),
          ),
        ),
        const SizedBox(height: 10),
        Text(label, style: const TextStyle(color: Colors.white, fontSize: 13)),
      ],
    );
  }

  Widget _smallAction(
    IconData icon,
    String label, {
    bool active = false,
    VoidCallback? onTap,
  }) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: active
                  ? const Color(0xFF25D366)
                  : Colors.white.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 11),
        ),
      ],
    );
  }
}
