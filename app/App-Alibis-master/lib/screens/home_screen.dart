// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/evidence_service.dart';
import 'video_player_screen.dart';
import 'video_gallery_screen.dart';
import '../widgets/evidence_thumbnail.dart';
import 'full_map_screen.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'dart:async';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final EvidenceService _evidenceService = EvidenceService();
  final MapController _mapController = MapController();
  // Começa com uma posição padrão (SP)
  ll.LatLng _currentPosition = const ll.LatLng(-23.5505, -46.6333);
  bool _isSosActive = false;
  String _firstName = "";
  StreamSubscription<Position>? _positionStream;
  StreamSubscription<DocumentSnapshot>? _sosSubscription;

  @override
  void initState() {
    super.initState();
    _loadUserData();
    _startLocationTracking();
    _checkSosStatus();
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
              debugPrint('Erro no monitoramento SOS (HomeScreen): $error');
            },
          );
    }
  }

  Future<void> _loadUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      if (user.displayName != null && user.displayName!.isNotEmpty) {
        setState(() {
          _firstName = user.displayName!.split(' ')[0];
        });
      } else if (user.email != null) {
        setState(() {
          _firstName = user.email!.split('@')[0];
        });
      }

      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        if (doc.exists && mounted) {
          final data = doc.data() as Map<String, dynamic>;
          final String? nome = data['nome'] ?? data['name'];
          if (nome != null && nome.trim().isNotEmpty) {
            setState(() {
              _firstName = nome.trim().split(' ')[0];
            });
          }
        }
      } catch (e) {
        debugPrint('Erro ao carregar nome do usuário no Firestore: $e');
      }
    }
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    _sosSubscription?.cancel();
    super.dispose();
  }

  Future<void> _startLocationTracking() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) return;
      }

      // Tenta pegar a última posição conhecida para atualizar o mapa rapidamente
      final Position? lastPosition = await Geolocator.getLastKnownPosition();
      if (lastPosition != null && mounted) {
        setState(() {
          _currentPosition = ll.LatLng(
            lastPosition.latitude,
            lastPosition.longitude,
          );
        });
        _mapController.move(_currentPosition, 15);
      }

      // Inicia o rastreamento em tempo real
      _positionStream =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 10,
            ),
          ).listen((Position position) {
            if (mounted) {
              final newPos = ll.LatLng(position.latitude, position.longitude);
              setState(() {
                _currentPosition = newPos;
              });
              _mapController.move(newPos, 15);

              final user = FirebaseAuth.instance.currentUser;
              if (user != null) {
                FirebaseFirestore.instance
                    .collection('users')
                    .doc(user.uid)
                    .set({
                      'latitude': position.latitude,
                      'longitude': position.longitude,
                      'last_location': GeoPoint(
                        position.latitude,
                        position.longitude,
                      ),
                      'last_update': FieldValue.serverTimestamp(),
                      'lastUpdate': FieldValue.serverTimestamp(),
                    }, SetOptions(merge: true))
                    .catchError((e) => debugPrint('Erro Firestore: $e'));
              }
            }
          }, onError: (e) => debugPrint('Erro GPS: $e'));
    } catch (e) {
      debugPrint('Erro ao iniciar rastreamento: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final double screenWidth = size.width;
    final double scale = screenWidth / 402;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: Stack(
        children: [
          SingleChildScrollView(
            child: Column(
              children: [
                // Topo com Degradê e Ondas (Conforme imagem)
                Stack(
                  children: [
                    Container(
                      height: 220 * scale,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: isDark
                              ? [const Color(0xFF0D47A1), colorScheme.surface]
                              : [
                                  const Color(0xFF4FC3F7),
                                  const Color(0xFFB3E5FC),
                                ],
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: -10,
                      left: 0,
                      right: 0,
                      child: Container(
                        height: 80 * scale,
                        decoration: BoxDecoration(
                          color: colorScheme.surface,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(50),
                          ),
                        ),
                      ),
                    ),
                    SafeArea(
                      child: Center(
                        child: Container(
                          margin: EdgeInsets.only(top: 40 * scale),
                          padding: EdgeInsets.symmetric(
                            horizontal: 24 * scale,
                            vertical: 12 * scale,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainer.withValues(
                              alpha: 0.8,
                            ),
                            borderRadius: BorderRadius.circular(15 * scale),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.1),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                          child: Text(
                            _firstName.isEmpty
                                ? 'Bem vindo, usuário'
                                : 'Bem vindo, $_firstName',
                            style: GoogleFonts.inter(
                              fontSize: 24 * scale,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 24 * scale),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Seu Colar com Bateria
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Seu Colar',
                                style: GoogleFonts.inter(
                                  fontSize: 18 * scale,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (_isSosActive) ...[
                                SizedBox(width: 8 * scale),
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 8 * scale,
                                    vertical: 2 * scale,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.red,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    'SOS ATIVO',
                                    style: GoogleFonts.shareTech(
                                      color: Colors.white,
                                      fontSize: 10 * scale,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                      SizedBox(height: 12 * scale),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () async {
                          String? trackedId;
                          final uid = FirebaseAuth.instance.currentUser?.uid;
                          if (uid != null) {
                            try {
                              final userDoc = await FirebaseFirestore.instance
                                  .collection('users')
                                  .doc(uid)
                                  .get()
                                  .timeout(const Duration(seconds: 2));
                              trackedId =
                                  userDoc.data()?['trackedDeviceId'] as String?;
                            } catch (e) {
                              debugPrint('Erro ao buscar trackedDeviceId: $e');
                            }
                          }

                          if (!mounted) return;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => FullMapScreen(
                                initialPosition: _currentPosition,
                                trackedUserId: trackedId,
                                isSosMode: _isSosActive,
                              ),
                            ),
                          );
                        },
                        child: Container(
                          width: double.infinity,
                          height: 120 * scale,
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(20 * scale),
                            border: Border.all(
                              color: _isSosActive
                                  ? Colors.red
                                  : colorScheme.primary.withValues(alpha: 0.1),
                              width: _isSosActive ? 2 : 1,
                            ),
                            boxShadow: _isSosActive
                                ? [
                                    BoxShadow(
                                      color: Colors.red.withValues(alpha: 0.2),
                                      blurRadius: 10,
                                      spreadRadius: 2,
                                    ),
                                  ]
                                : null,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: AbsorbPointer(
                            child: FlutterMap(
                              mapController: _mapController,
                              options: MapOptions(
                                initialCenter: _currentPosition,
                                initialZoom: 15,
                                interactionOptions: const InteractionOptions(
                                  flags: InteractiveFlag.none,
                                ),
                              ),
                              children: [
                                TileLayer(
                                  urlTemplate:
                                      'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                                  subdomains: const ['a', 'b', 'c'],
                                  userAgentPackageName:
                                      'com.example.alibis.pro',
                                  tileBuilder: isDark
                                      ? (context, tileWidget, tile) =>
                                            ColorFiltered(
                                              colorFilter:
                                                  const ColorFilter.matrix([
                                                    -0.8,
                                                    0.0,
                                                    0.0,
                                                    0.0,
                                                    255.0,
                                                    0.0,
                                                    -0.8,
                                                    0.0,
                                                    0.0,
                                                    255.0,
                                                    0.0,
                                                    0.0,
                                                    -0.8,
                                                    0.0,
                                                    255.0,
                                                    0.0,
                                                    0.0,
                                                    0.0,
                                                    1.0,
                                                    0.0,
                                                  ]),
                                              child: tileWidget,
                                            )
                                      : null,
                                ),
                                MarkerLayer(
                                  markers: [
                                    Marker(
                                      point: _currentPosition,
                                      width: 80 * scale,
                                      height: 80 * scale,
                                      child: _isSosActive
                                          ? _MapPulseMarker(scale: scale)
                                          : Icon(
                                              Icons.location_on,
                                              color: isDark
                                                  ? colorScheme.primary
                                                  : Colors.red,
                                              size: 32 * scale,
                                            ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: 20 * scale),

                      // Filmagens Recentes
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Filmagens Recentes',
                            style: GoogleFonts.inter(
                              fontSize: 16 * scale,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () async {
                              debugPrint('Navegando para Galeria de Vídeos');
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      const VideoGalleryScreen(),
                                ),
                              );
                            },
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 8 * scale,
                                vertical: 4 * scale,
                              ),
                              child: Text(
                                'Ver Tudo',
                                style: TextStyle(
                                  color: colorScheme.primary,
                                  fontSize: 12 * scale,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 12 * scale),
                      StreamBuilder<List<EvidenceVideo>>(
                        stream: _evidenceService.watchVideos(),
                        builder: (context, snapshot) {
                          final videos =
                              snapshot.data ?? const <EvidenceVideo>[];
                          if (snapshot.hasError) {
                            return _buildEvidenceMessage(
                              'Erro ao carregar evidências',
                              Icons.cloud_off,
                              scale,
                            );
                          }
                          if (!snapshot.hasData) {
                            return const SizedBox(
                              height: 100,
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }
                          if (videos.isEmpty) {
                            return _buildEvidenceMessage(
                              'Nenhuma evidência disponível',
                              Icons.videocam_off_outlined,
                              scale,
                            );
                          }

                          return SizedBox(
                            height: 100 * scale,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              itemCount: videos.take(5).length,
                              itemBuilder: (context, index) {
                                final evidence = videos[index];
                                final canPlay = evidence.url.isNotEmpty;
                                return Container(
                                  width: 80 * scale,
                                  margin: EdgeInsets.only(right: 12 * scale),
                                  child: Material(
                                    color: colorScheme.surfaceContainer,
                                    borderRadius: BorderRadius.circular(
                                      15 * scale,
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(
                                        15 * scale,
                                      ),
                                      onTap: !canPlay
                                          ? null
                                          : () => Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (context) =>
                                                    VideoPlayerScreen.network(
                                                      videoUrl: evidence.url,
                                                      title:
                                                          'Evidência ${evidence.id}',
                                                      isAvi: evidence.isAvi,
                                                    ),
                                              ),
                                            ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(
                                          15 * scale,
                                        ),
                                        child: EvidenceThumbnail(
                                          url: evidence.url,
                                          evidenceId: evidence.id,
                                          isAvi: evidence.isAvi,
                                          iconSize: 30 * scale,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          );
                        },
                      ),
                      SizedBox(height: 24 * scale),

                      // Botões de Ação
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildIconButton(
                            context,
                            'Emergência',
                            Icons.warning_amber_rounded,
                            () => Navigator.pushNamed(context, '/emergency'),
                            scale,
                          ),
                          _buildIconButton(
                            context,
                            'Câmera',
                            Icons.camera_alt_outlined,
                            () => Navigator.pushNamed(context, '/camera'),
                            scale,
                          ),
                          _buildIconButton(
                            context,
                            'Customizar',
                            Icons.edit_outlined,
                            () =>
                                Navigator.pushNamed(context, '/customization'),
                            scale,
                          ),
                          _buildIconButton(
                            context,
                            'Ajustes',
                            Icons.settings_outlined,
                            () => Navigator.pushNamed(context, '/settings'),
                            scale,
                          ),
                        ],
                      ),
                      SizedBox(height: 40 * scale),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEvidenceMessage(String message, IconData icon, double scale) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 100 * scale,
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: colorScheme.primary.withOpacity(0.35)),
            const SizedBox(width: 8),
            Text(message, style: TextStyle(fontSize: 12 * scale)),
          ],
        ),
      ),
    );
  }

  Widget _buildIconButton(
    BuildContext context,
    String label,
    IconData icon,
    VoidCallback onTap,
    double scale,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 65 * scale,
            height: 65 * scale,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(18 * scale),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 5,
                ),
              ],
            ),
            child: Icon(
              icon,
              color: colorScheme.primary.withValues(alpha: 0.8),
              size: 28 * scale,
            ),
          ),
          SizedBox(height: 8 * scale),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 10 * scale,
              color: colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }

  void _showTrackUserDialog(String name, String uid) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('RASTREAR $name?'),
        content: Text('Deseja visualizar a localização de $name no mapa?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('NÃO'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => FullMapScreen(
                    initialPosition: _currentPosition,
                    trackedUserId: uid,
                    title: 'RASTR. $name',
                  ),
                ),
              );
            },
            child: const Text('SIM'),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatar(
    String name,
    String? photoUrl,
    double scale,
    ColorScheme colorScheme, {
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: EdgeInsets.only(right: 20 * scale),
        child: Column(
          children: [
            CircleAvatar(
              radius: 30 * scale,
              backgroundColor: colorScheme.surfaceContainer,
              backgroundImage: (photoUrl != null && photoUrl.isNotEmpty)
                  ? NetworkImage(photoUrl)
                  : null,
              child: (photoUrl == null || photoUrl.isEmpty)
                  ? Icon(
                      Icons.person,
                      color: colorScheme.primary.withValues(alpha: 0.5),
                      size: 30 * scale,
                    )
                  : null,
            ),
            SizedBox(height: 6 * scale),
            Text(
              name,
              style: GoogleFonts.inter(
                fontSize: 11 * scale,
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w500,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _MapPulseMarker extends StatefulWidget {
  final double scale;
  const _MapPulseMarker({required this.scale});

  @override
  State<_MapPulseMarker> createState() => _MapPulseMarkerState();
}

class _MapPulseMarkerState extends State<_MapPulseMarker>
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
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 60 * widget.scale * _controller.value,
              height: 60 * widget.scale * _controller.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.red.withOpacity(1 - _controller.value),
              ),
            ),
            Icon(Icons.location_on, color: Colors.red, size: 32 * widget.scale),
          ],
        );
      },
    );
  }
}
