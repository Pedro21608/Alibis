// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:latlong2/latlong.dart' as ll;
import '../main.dart';
import '../screens/full_map_screen.dart';
import 'package:flutter/material.dart';

class NotificationService {
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();

  static Future<void> initialize() async {
    // Solicitar permissão (iOS)
    NotificationSettings settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      debugPrint('Permissão de notificações concedida');
    }

    // Configurar notificações locais para Android
    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    
    const InitializationSettings initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
    );

    await _localNotifications.initialize(initializationSettings);

    // Obter Token do FCM e salvar no Firestore se houver usuário
    await updateToken();

    // Ouvir mensagens em primeiro plano
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      debugPrint('Mensagem recebida em primeiro plano: ${message.notification?.title}');
      _showLocalNotification(message);
    });

    // Ouvir cliques na notificação quando o app está em segundo plano mas aberto
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      debugPrint('App aberto via notificação: ${message.data}');
      _handleNotificationClick(message.data);
    });

    // Ouvir token refresh
    _messaging.onTokenRefresh.listen((token) {
      updateToken(token: token);
    });
  }

  static Future<void> updateToken({String? token}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        // Adicionado timeout para evitar que o login trave em dispositivos sem Google Play Services
        final fcmToken = token ?? await _messaging.getToken().timeout(const Duration(seconds: 5));
        if (fcmToken != null) {
          await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
            'fcmToken': fcmToken,
          }, SetOptions(merge: true));
          debugPrint('FCM Token atualizado para o usuário ${user.uid}');
        }
      } catch (e) {
        debugPrint('Erro ao atualizar FCM Token (Silencioso): $e');
      }
    }
  }

  static void _handleNotificationClick(Map<String, dynamic> data) {
    if (data['type'] == 'SOS_ALERT') {
      final userId = data['userId'];
      final lat = double.tryParse(data['latitude'] ?? '');
      final lng = double.tryParse(data['longitude'] ?? '');

      if (userId != null && lat != null && lng != null) {
        navigatorKey.currentState?.push(
          MaterialPageRoute(
            builder: (context) => FullMapScreen(
              initialPosition: ll.LatLng(lat, lng),
              trackedUserId: userId,
              title: 'ALERTA SOS',
              isSosMode: true,
            ),
          ),
        );
      }
    }
  }

  static void _showLocalNotification(RemoteMessage message) {
    RemoteNotification? notification = message.notification;
    AndroidNotification? android = message.notification?.android;

    if (notification != null && android != null) {
      _localNotifications.show(
        notification.hashCode,
        notification.title,
        notification.body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'sos_channel',
            'SOS Alerts',
            channelDescription: 'Notifications for emergency SOS alerts',
            importance: Importance.max,
            priority: Priority.high,
            showWhen: true,
          ),
        ),
        payload: jsonEncode(message.data),
      );
    }
  }

  // Nota: O envio de notificações deve idealmente ser feito via Firebase Cloud Functions
  // por motivos de segurança e para evitar expor chaves de API do servidor no cliente.
  // No entanto, para fins de prototipagem, as funções de trigger podem ser disparadas
  // via Firestore Cloud Functions.
}
