// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:async';
import '../services/evidence_service.dart';
import 'video_player_screen.dart';
import '../widgets/evidence_thumbnail.dart';

class VideoGalleryScreen extends StatefulWidget {
  const VideoGalleryScreen({super.key});

  @override
  State<VideoGalleryScreen> createState() => _VideoGalleryScreenState();
}

class _VideoGalleryScreenState extends State<VideoGalleryScreen> {
  final EvidenceService _evidenceService = EvidenceService();
  late final Future<bool> _adminAccess = _hasAdminClaim();

  Future<bool> _hasAdminClaim() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;

    final token = await user.getIdTokenResult();
    return token.claims?['admin'] == true;
  }

  Future<void> _renameEvidence(EvidenceVideo evidence) async {
    final controller = TextEditingController(
      text: evidence.displayName ?? 'Evidência ${evidence.id}',
    );
    String? name;
    try {
      name = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Renomear vídeo'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Nome da evidência',
              hintText: 'Ex: Evidência do dia 17',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, controller.text.trim()),
              child: const Text('Salvar'),
            ),
          ],
        ),
      );
    } finally {
      Timer(const Duration(milliseconds: 350), controller.dispose);
    }
    if (!mounted || name == null || name.isEmpty) return;

    try {
      await FirebaseFirestore.instance
          .collection('evidencias')
          .doc(evidence.id)
          .set({'display_name': name}, SetOptions(merge: true));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Nome do vídeo atualizado.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Não foi possível renomear o vídeo: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: Text(
          'GALERIA DE VÍDEOS',
          style: GoogleFonts.shareTech(letterSpacing: 2),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      body: FutureBuilder<bool>(
        future: _adminAccess,
        builder: (context, accessSnapshot) {
          if (accessSnapshot.hasError) {
            return _buildMessage(
              colorScheme,
              'Não foi possível verificar o acesso administrativo.',
              Icons.cloud_off,
            );
          }
          if (accessSnapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (accessSnapshot.data != true) {
            return _buildUnauthorizedState(colorScheme);
          }

          return StreamBuilder<List<EvidenceVideo>>(
            stream: _evidenceService.watchVideos(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _buildMessage(
                  colorScheme,
                  'Não foi possível carregar as evidências.',
                  Icons.cloud_off,
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final videos = snapshot.data!;
              if (videos.isEmpty) {
                return _buildMessage(
                  colorScheme,
                  'Nenhuma evidência de vídeo encontrada',
                  Icons.video_library_outlined,
                );
              }

              return GridView.builder(
                padding: const EdgeInsets.all(24),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 20,
                  mainAxisSpacing: 20,
                  childAspectRatio: 0.8,
                ),
                itemCount: videos.length,
                itemBuilder: (context, index) {
                  final evidence = videos[index];
                  final fileName = evidence.displayName?.isNotEmpty == true
                      ? evidence.displayName!
                      : 'Evidência ${evidence.id}';
                  final isProcessing =
                      evidence.conversionStatus == 'processing';
                  final hasConversionError =
                      evidence.conversionStatus == 'error';
                  final canPlay = evidence.url.isNotEmpty;

                  return GestureDetector(
                    onTap: !canPlay || isProcessing || hasConversionError
                        ? null
                        : () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => VideoPlayerScreen.network(
                                  videoUrl: evidence.url,
                                  title: fileName,
                                  isAvi: evidence.isAvi,
                                ),
                              ),
                            );
                          },
                    child: Container(
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: EvidenceThumbnail(
                                url: evidence.url,
                                evidenceId: evidence.id,
                                isAvi: evidence.isAvi,
                                iconSize: 42,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              fileName,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Text(
                            isProcessing
                                ? 'Convertendo para MP4...'
                                : hasConversionError
                                ? 'Falha na conversão'
                                : evidence.isAvi && !evidence.hasConvertedVideo
                                ? 'Converter no celular'
                                : evidence.status,
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              color: colorScheme.primary,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Renomear vídeo',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () => _renameEvidence(evidence),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildUnauthorizedState(ColorScheme colorScheme) {
    return _buildMessage(
      colorScheme,
      'Acesso restrito à conta de demonstração.',
      Icons.lock_outline,
    );
  }

  Widget _buildMessage(ColorScheme colorScheme, String message, IconData icon) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 64,
            color: colorScheme.onSurface.withValues(alpha: 0.2),
          ),
          const SizedBox(height: 16),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
