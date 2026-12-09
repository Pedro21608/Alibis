// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:async';
import 'trusted_contacts_screen.dart';
import 'fake_call_screen.dart';
import '../services/location_service.dart';
import '../services/audio_service.dart';

class EmergencyScreen extends StatefulWidget {
  const EmergencyScreen({super.key});

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> {
  bool _isSosActive = false;
  bool _isRecording = false;
  final LocationService _locationService = LocationService();
  final AudioService _audioService = AudioService();
  StreamSubscription<DocumentSnapshot>? _sosSubscription;

  @override
  void initState() {
    super.initState();
    _checkSosStatus();
    _checkRecordingStatus();
  }

  Future<void> _checkRecordingStatus() async {
    final recording = await _audioService.isRecording();
    if (mounted) {
      setState(() {
        _isRecording = recording;
      });
    }
  }

  void _checkSosStatus() {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      _sosSubscription = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots()
          .listen(
            (snapshot) {
              if (snapshot.exists && mounted) {
                final data = snapshot.data() as Map<String, dynamic>;
                setState(() {
                  _isSosActive = data['is_sos_active'] ?? false;
                });
              }
            },
            onError: (error) {
              debugPrint('Erro no monitoramento SOS (EmergencyScreen): $error');
            },
          );
    }
  }

  @override
  void dispose() {
    _sosSubscription?.cancel();
    super.dispose();
  }

  Future<void> _toggleAudioRecording() async {
    if (_isRecording) {
      await _audioService.stopRecording();
      setState(() => _isRecording = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gravação salva e disponível na Galeria.'),
          ),
        );
      }
    } else {
      final started = await _audioService.startRecording();
      if (started) {
        setState(() => _isRecording = true);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Gravação em segundo plano iniciada.'),
            ),
          );
        }
      }
    }
  }

  Future<void> _toggleSOS() async {
    final newState = !_isSosActive;

    try {
      if (newState) {
        // Ativa o estado de SOS no Firestore em primeiro lugar
        await _locationService.setSosStatus(true);
        if (mounted) {
          setState(() => _isSosActive = true);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('SOS ATIVADO! Alerta de emergência enviado.'),
              backgroundColor: Colors.red,
            ),
          );
        }
        // Em seguida inicia o rastreamento GPS em segundo plano sem abortar caso haja erro no GPS
        try {
          await _locationService.startTracking();
        } catch (gpsError) {
          debugPrint('Aviso GPS ao ativar SOS: $gpsError');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('SOS ativo. Aviso GPS: $gpsError'),
                backgroundColor: Colors.orange,
              ),
            );
          }
        }
      } else {
        _locationService.stopTracking();
        await _locationService.setSosStatus(false);
        if (mounted) {
          setState(() => _isSosActive = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('SOS Desativado.'),
              backgroundColor: Colors.blue,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        String msg = 'Erro ao alterar SOS: $e';
        if (e.toString().contains('permission-denied')) {
          msg =
              'Permissão negada pelo Firebase! Atualize as Regras do Firestore no Console do Firebase (veja o arquivo firestore.rules criado no projeto).';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  Future<void> _makeCall(String number) async {
    final Uri url = Uri.parse('tel:$number');
    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      } else {
        throw 'Nenhum aplicativo de telefone disponível.';
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Não foi possível abrir a ligação: $e'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final double scale = MediaQuery.of(context).size.width / 402;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: Text(
          'EMERGÊNCIA',
          style: GoogleFonts.shareTech(letterSpacing: 2),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(24 * scale),
        child: Column(
          children: [
            SizedBox(height: 40 * scale),

            // Botão de Pânico com Layout Estático
            SizedBox(
              width: 200 * scale,
              height: 200 * scale,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  if (_isSosActive)
                    Positioned.fill(
                      child: Center(child: _PulseCircle(scale: scale)),
                    ),
                  GestureDetector(
                    onLongPress: _toggleSOS,
                    child: Container(
                      width: 200 * scale,
                      height: 200 * scale,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _isSosActive ? Colors.red.shade900 : Colors.red,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.red.withOpacity(0.3),
                            blurRadius: 30,
                            spreadRadius: 5,
                          ),
                        ],
                      ),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _isSosActive
                                  ? Icons.security
                                  : Icons.warning_amber_rounded,
                              size: 60 * scale,
                              color: Colors.white,
                            ),
                            Text(
                              _isSosActive ? 'ATIVO' : 'SOS',
                              style: GoogleFonts.shareTech(
                                color: Colors.white,
                                fontSize: 32 * scale,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 20 * scale),
            Text(
              _isSosActive
                  ? 'Segure para desativar SOS'
                  : 'Segure para ativar SOS',
              style: GoogleFonts.inter(
                color: colorScheme.onSurface.withOpacity(0.5),
              ),
            ),

            // Status SOS (Mantendo espaço reservado para evitar layout jump)
            Opacity(
              opacity: _isSosActive ? 1.0 : 0.0,
              child: Column(
                children: [
                  SizedBox(height: 32 * scale),
                  Text(
                    'MODO SOS ATIVADO',
                    style: GoogleFonts.shareTech(
                      color: Colors.red,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),

            SizedBox(height: 32 * scale),

            // Card Principal de Destaque para Contatos de Confiança
            _buildFeaturedTrustedContactsCard(scale, colorScheme),

            SizedBox(height: 24 * scale),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'LIGAÇÕES DE EMERGÊNCIA',
                style: GoogleFonts.shareTech(
                  color: colorScheme.onSurface.withValues(alpha: 0.5),
                  fontSize: 14 * scale,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            SizedBox(height: 12 * scale),

            // Contatos Padrão de Emergência
            _buildActionTile(
              'POLÍCIA MILITAR',
              '190',
              Icons.local_police,
              Colors.redAccent,
              scale,
              () => _makeCall('190'),
            ),
            _buildActionTile(
              'SAMU',
              '192',
              Icons.medical_services,
              Colors.orange,
              scale,
              () => _makeCall('192'),
            ),

            SizedBox(height: 24 * scale),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'FERRAMENTAS DE PROTEÇÃO',
                style: GoogleFonts.shareTech(
                  color: colorScheme.onSurface.withValues(alpha: 0.5),
                  fontSize: 14 * scale,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            SizedBox(height: 12 * scale),

            _buildActionTile(
              'LIGAÇÃO FAKE',
              'Simular chamada recebida',
              Icons.phone_callback_outlined,
              Colors.blue,
              scale,
              () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const FakeCallScreen(),
                  ),
                );
              },
            ),

            _buildActionTile(
              'GRAVAÇÃO SILENCIOSA',
              _isRecording
                  ? 'Gravando em segundo plano...'
                  : 'Gravar áudio ocultamente',
              _isRecording ? Icons.mic : Icons.mic_off_outlined,
              _isRecording ? Colors.red : Colors.purple,
              scale,
              _toggleAudioRecording,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeaturedTrustedContactsCard(
    double scale,
    ColorScheme colorScheme,
  ) {
    final user = FirebaseAuth.instance.currentUser;

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(user?.uid)
          .collection('trusted_contacts')
          .snapshots(),
      builder: (context, snapshot) {
        final count = snapshot.data?.docs.length ?? 0;
        final subText = count == 0
            ? 'Nenhum contato ativo • Toque para cadastrar quem receberá os alertas do Alibis'
            : '$count contato${count > 1 ? "s" : ""} cadastrado${count > 1 ? "s" : ""} para alertas do Alibis';

        return Container(
          margin: EdgeInsets.symmetric(vertical: 8 * scale),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24 * scale),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                colorScheme.primary,
                colorScheme.primary.withValues(alpha: 0.85),
                colorScheme.surfaceContainer,
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: colorScheme.primary.withValues(alpha: 0.35),
                blurRadius: 16,
                spreadRadius: 2,
                offset: const Offset(0, 6),
              ),
            ],
            border: Border.all(
              color: colorScheme.primary.withValues(alpha: 0.45),
              width: 1,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(24 * scale),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const TrustedContactsScreen(),
                  ),
                );
              },
              child: Padding(
                padding: EdgeInsets.all(20 * scale),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: Icon(
                        Icons.arrow_forward_ios_rounded,
                        color: Colors.white,
                        size: 18 * scale,
                      ),
                    ),
                    SizedBox(height: 14 * scale),
                    Row(
                      children: [
                        Container(
                          width: 56 * scale,
                          height: 56 * scale,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.2),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.family_restroom_rounded,
                            color: colorScheme.primary,
                            size: 32 * scale,
                          ),
                        ),
                        SizedBox(width: 16 * scale),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'CONTATOS DO ALIBIS',
                                style: GoogleFonts.shareTech(
                                  fontSize: 18 * scale,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.2,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(height: 4 * scale),
                              Text(
                                subText,
                                style: GoogleFonts.inter(
                                  fontSize: 11 * scale,
                                  color: Colors.white.withValues(alpha: 0.9),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 16 * scale),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  const TrustedContactsScreen(),
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: colorScheme.primary,
                          padding: EdgeInsets.symmetric(vertical: 12 * scale),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14 * scale),
                          ),
                          elevation: 2,
                        ),
                        icon: const Icon(Icons.settings_suggest_rounded),
                        label: Text(
                          'CONFIGURAR CONTATOS DO ALIBIS',
                          style: GoogleFonts.shareTech(
                            fontSize: 13 * scale,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildActionTile(
    String title,
    String sub,
    IconData icon,
    Color color,
    double scale,
    VoidCallback onTap,
  ) {
    return Card(
      margin: EdgeInsets.only(bottom: 16 * scale),
      elevation: 0,
      color: color.withOpacity(0.05),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20 * scale),
        side: BorderSide(color: color.withOpacity(0.1)),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: EdgeInsets.symmetric(
          horizontal: 20 * scale,
          vertical: 8 * scale,
        ),
        leading: Icon(icon, color: color, size: 28 * scale),
        title: Text(
          title,
          style: GoogleFonts.inter(
            fontWeight: FontWeight.bold,
            fontSize: 14 * scale,
          ),
        ),
        subtitle: Text(
          sub,
          style: GoogleFonts.shareTech(color: color.withOpacity(0.7)),
        ),
        trailing: Icon(
          Icons.arrow_forward_ios,
          size: 14 * scale,
          color: color.withOpacity(0.3),
        ),
      ),
    );
  }
}

class _PulseCircle extends StatefulWidget {
  final double scale;
  const _PulseCircle({required this.scale});

  @override
  State<_PulseCircle> createState() => _PulseCircleState();
}

class _PulseCircleState extends State<_PulseCircle>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Container(
          width:
              (200 * widget.scale) + (100 * widget.scale * _controller.value),
          height:
              (200 * widget.scale) + (100 * widget.scale * _controller.value),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.red.withOpacity(1 - _controller.value),
          ),
        );
      },
    );
  }
}
