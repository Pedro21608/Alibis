// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:google_fonts/google_fonts.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/privacy_service.dart';

class FullMapScreen extends StatefulWidget {
  final ll.LatLng initialPosition;
  final String? trackedUserId;
  final String? title;
  final bool isSosMode;
  final bool hideAppBar;

  const FullMapScreen({
    super.key,
    required this.initialPosition,
    this.trackedUserId,
    this.title,
    this.isSosMode = false,
    this.hideAppBar = false,
  });

  @override
  State<FullMapScreen> createState() => _FullMapScreenState();
}

class _FullMapScreenState extends State<FullMapScreen>
    with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  StreamSubscription<DocumentSnapshot>? _subscription;
  ll.LatLng? _lastTrackedPos;
  bool _followUser = true;
  AnimationController? _moveController;
  String _status = 'conectando...';
  DateTime? _lastSeen;
  bool _canSeeLocation = true;
  String? _trackedUserName;

  ll.LatLng get _safeInitialPosition {
    final lat = widget.initialPosition.latitude;
    final lng = widget.initialPosition.longitude;
    if (!lat.isFinite ||
        !lng.isFinite ||
        lat < -90 ||
        lat > 90 ||
        lng < -180 ||
        lng > 180) {
      return const ll.LatLng(-23.5505, -46.6333);
    }
    return widget.initialPosition;
  }

  @override
  void initState() {
    super.initState();
    _dynamicSosMode = widget.isSosMode;
    if (!widget.initialPosition.latitude.isFinite ||
        !widget.initialPosition.longitude.isFinite) {
      _lastTrackedPos = null;
    } else {
      _lastTrackedPos = null;
    }
    _checkPrivacyAndSetup();
  }

  Future<void> _checkPrivacyAndSetup() async {
    if (widget.trackedUserId != null) {
      final allowed = await PrivacyService().canSeeLocation(
        widget.trackedUserId!,
      );
      if (mounted) {
        setState(() => _canSeeLocation = allowed);
        if (allowed) {
          _setupTracking();
        } else {
          setState(() => _status = 'acesso negado');
        }
      }
    } else {
      _setupTracking();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _moveController?.dispose();
    super.dispose();
  }

  void _setupTracking() {
    final user = FirebaseAuth.instance.currentUser;
    final targetId = widget.trackedUserId ?? user?.uid;

    if (targetId != null) {
      _subscription = FirebaseFirestore.instance
          .collection('users')
          .doc(targetId)
          .snapshots()
          .listen(
            (snapshot) {
              if (snapshot.exists) {
                final data = snapshot.data() as Map<String, dynamic>;
                if (data.containsKey('latitude') &&
                    data.containsKey('longitude')) {
                  final lat = double.tryParse(data['latitude'].toString());
                  final lng = double.tryParse(data['longitude'].toString());
                  if (lat == null ||
                      lng == null ||
                      !lat.isFinite ||
                      !lng.isFinite ||
                      lat < -90 ||
                      lat > 90 ||
                      lng < -180 ||
                      lng > 180) {
                    return;
                  }
                  final newPos = ll.LatLng(lat, lng);

                  final bool firestoreSos = data['is_sos_active'] ?? false;
                  final String name =
                      data['nome'] ??
                      (data['email'] != null
                          ? data['email'].split('@')[0]
                          : 'Usuário');

                  final dynamic lastActive =
                      data['lastActive'] ??
                      data['updatedAt'] ??
                      data['lastUpdate'];
                  if (lastActive is Timestamp) {
                    _lastSeen = lastActive.toDate();
                    final diff = DateTime.now()
                        .difference(_lastSeen!)
                        .inMinutes;
                    _status = diff < 2 ? 'online' : 'visto há $diff min';
                  } else {
                    _status = 'rastreando';
                  }

                  if (mounted) {
                    setState(() {
                      _lastTrackedPos = newPos;
                      _trackedUserName = name;
                      _dynamicSosMode = widget.isSosMode || firestoreSos;
                    });

                    if (_lastTrackedPos == null) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) {
                          _mapController.move(newPos, 15);
                        }
                      });
                    } else if (newPos.latitude != _lastTrackedPos!.latitude ||
                        newPos.longitude != _lastTrackedPos!.longitude) {
                      if (_followUser) {
                        _animatedMapMove(newPos, _mapController.camera.zoom);
                      }
                    }
                  }
                }
              }
            },
            onError: (error) {
              debugPrint(
                'Erro no rastreamento em tempo real (FullMapScreen): $error',
              );
            },
          );
    }
  }

  bool _dynamicSosMode = false;

  void _animatedMapMove(ll.LatLng destLocation, double destZoom) {
    if (!destLocation.latitude.isFinite ||
        !destLocation.longitude.isFinite ||
        !destZoom.isFinite) {
      return;
    }
    _moveController?.dispose();
    _moveController = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );

    final latTween = Tween<double>(
      begin: _mapController.camera.center.latitude,
      end: destLocation.latitude,
    );
    final lngTween = Tween<double>(
      begin: _mapController.camera.center.longitude,
      end: destLocation.longitude,
    );
    final zoomTween = Tween<double>(
      begin: _mapController.camera.zoom,
      end: destZoom,
    );

    final Animation<double> animation = CurvedAnimation(
      parent: _moveController!,
      curve: Curves.fastOutSlowIn,
    );

    _moveController!.addListener(() {
      if (mounted) {
        _mapController.move(
          ll.LatLng(latTween.evaluate(animation), lngTween.evaluate(animation)),
          zoomTween.evaluate(animation),
        );
      }
    });

    _moveController!.forward();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: widget.hideAppBar
          ? null
          : AppBar(
              title: Text(
                widget.title ??
                    (_trackedUserName != null
                        ? 'RASTR.: ${_trackedUserName!.toUpperCase()}'
                        : 'RASTREAMENTO GPS'),
                style: GoogleFonts.shareTech(letterSpacing: 2, fontSize: 18),
              ),
              centerTitle: true,
              backgroundColor: colorScheme.surface.withValues(alpha: 0.8),
              elevation: 0,
              iconTheme: IconThemeData(color: colorScheme.onSurface),
            ),
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          Builder(
            builder: (context) {
              if (!_canSeeLocation) {
                return Container(
                  color: colorScheme.surface,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.lock_outline,
                          size: 64,
                          color: Colors.grey,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'PRIVACIDADE ATIVA',
                          style: GoogleFonts.shareTech(fontSize: 24),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Este usuário não autorizou você como contato confiável.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                );
              }

              final trackedPos = _lastTrackedPos ?? _safeInitialPosition;

              return FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _safeInitialPosition,
                  initialZoom: 15,
                  onPositionChanged: (position, hasGesture) {
                    if (hasGesture && _followUser) {
                      setState(() => _followUser = false);
                    }
                  },
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',
                    subdomains: const ['a', 'b', 'c'],
                    userAgentPackageName: 'com.example.alibis.pro',
                    tileBuilder: isDarkMode
                        ? (context, tileWidget, tile) {
                            return ColorFiltered(
                              colorFilter: const ColorFilter.matrix([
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
                            );
                          }
                        : null,
                  ),
                  MarkerLayer(
                    markers: [
                      if (_dynamicSosMode)
                        Marker(
                          point: trackedPos,
                          width: 120,
                          height: 120,
                          child: const _MapPulseCircle(),
                        ),
                      Marker(
                        point: trackedPos,
                        width: 50,
                        height: 50,
                        child: Icon(
                          _dynamicSosMode ? Icons.security : Icons.location_on,
                          color: _dynamicSosMode
                              ? Colors.red
                              : (isDarkMode ? colorScheme.primary : Colors.red),
                          size: _dynamicSosMode ? 45 : 40,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          if (_dynamicSosMode)
            Positioned(
              top: MediaQuery.of(context).padding.top + 70,
              left: 20,
              right: 20,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      const BoxShadow(color: Colors.black26, blurRadius: 10),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'EMERGÊNCIA: ${_trackedUserName?.toUpperCase() ?? "USUÁRIO"}',
                        style: GoogleFonts.inter(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Positioned(
            bottom: 110,
            right: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surface.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colorScheme.primary.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        _status.toUpperCase(),
                        style: GoogleFonts.shareTech(
                          color: _status == 'online'
                              ? Colors.green
                              : colorScheme.primary,
                          fontSize: 14,
                        ),
                      ),
                      if (_lastSeen != null)
                        Text(
                          'SINAL GPS ATUALIZADO',
                          style: GoogleFonts.inter(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'follow',
        onPressed: () {
          setState(() => _followUser = true);
          if (_lastTrackedPos != null) {
            _animatedMapMove(_lastTrackedPos!, 15);
          }
        },
        backgroundColor: _followUser
            ? colorScheme.primary
            : colorScheme.surface,
        child: Icon(
          Icons.my_location,
          color: _followUser ? colorScheme.onPrimary : colorScheme.primary,
        ),
      ),
    );
  }
}

class _MapPulseCircle extends StatefulWidget {
  const _MapPulseCircle();

  @override
  State<_MapPulseCircle> createState() => _MapPulseCircleState();
}

class _MapPulseCircleState extends State<_MapPulseCircle>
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
        return Center(
          child: Container(
            width: 40 + (80 * _controller.value),
            height: 40 + (80 * _controller.value),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.red.withValues(
                alpha: 0.4 * (1 - _controller.value),
              ),
              border: Border.all(
                color: Colors.red.withValues(alpha: 1 - _controller.value),
                width: 2,
              ),
            ),
          ),
        );
      },
    );
  }
}
