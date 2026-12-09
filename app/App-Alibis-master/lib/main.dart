// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_options.dart';
import 'screens/login_screen.dart';
import 'screens/signup_screen.dart';
import 'screens/home_screen.dart';
import 'screens/emergency_screen.dart';
import 'screens/camera_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/customization_screen.dart';
import 'screens/video_gallery_screen.dart';
import 'services/notification_service.dart';

final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.system);
final ValueNotifier<Color> colorNotifier = ValueNotifier(
  const Color(0xFF074E74),
);
final ValueNotifier<bool> animationsNotifier = ValueNotifier(true);
final ValueNotifier<bool> highContrastNotifier = ValueNotifier(false);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final preferences = await SharedPreferences.getInstance();
  animationsNotifier.value =
      preferences.getBool('interface_animations') ?? true;
  highContrastNotifier.value = preferences.getBool('high_contrast') ?? false;

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('Erro ao inicializar Firebase: $e');
  }

  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
    ),
  );

  // A interface precisa iniciar mesmo que câmera ou notificações demorem.
  runApp(const MyApp());

  _initializeOptionalServices();
}

Future<void> _initializeOptionalServices() async {
  try {
    await NotificationService.initialize().timeout(const Duration(seconds: 10));
  } catch (e) {
    debugPrint('Aviso: notificações indisponíveis: $e');
  }
}

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, currentMode, _) {
        return ValueListenableBuilder<Color>(
          valueListenable: colorNotifier,
          builder: (context, currentColor, _) {
            return ValueListenableBuilder<bool>(
              valueListenable: animationsNotifier,
              builder: (context, animationsEnabled, _) {
                return ValueListenableBuilder<bool>(
                  valueListenable: highContrastNotifier,
                  builder: (context, highContrast, _) {
                    final lightColorScheme =
                        ColorScheme.fromSeed(
                          seedColor: currentColor,
                          brightness: Brightness.light,
                        ).copyWith(
                          surface: const Color(0xFFEEF9FF),
                          surfaceContainer: const Color(0xFFBEE8FF),
                          outline: highContrast ? Colors.black : null,
                          onSurface: highContrast ? Colors.black : null,
                          primary: highContrast ? Colors.black : null,
                        );
                    final darkColorScheme =
                        ColorScheme.fromSeed(
                          seedColor: currentColor,
                          brightness: Brightness.dark,
                        ).copyWith(
                          surface: const Color(0xFF0A1218),
                          surfaceContainer: const Color(0xFF16252E),
                          outline: highContrast ? Colors.white : null,
                          onSurface: highContrast ? Colors.white : null,
                          primary: highContrast ? Colors.yellow : null,
                        );
                    return MaterialApp(
                      title: 'Alibis',
                      navigatorKey: navigatorKey,
                      debugShowCheckedModeBanner: false,
                      themeMode: currentMode,
                      theme: ThemeData(
                        useMaterial3: true,
                        colorScheme: lightColorScheme,
                        textTheme: GoogleFonts.interTextTheme(),
                        pageTransitionsTheme: animationsEnabled
                            ? const PageTransitionsTheme()
                            : const PageTransitionsTheme(
                                builders: {
                                  TargetPlatform.android:
                                      _NoTransitionsBuilder(),
                                  TargetPlatform.iOS: _NoTransitionsBuilder(),
                                },
                              ),
                      ),
                      darkTheme: ThemeData(
                        useMaterial3: true,
                        colorScheme: darkColorScheme,
                        textTheme: GoogleFonts.interTextTheme(
                          ThemeData.dark().textTheme,
                        ),
                        pageTransitionsTheme: animationsEnabled
                            ? const PageTransitionsTheme()
                            : const PageTransitionsTheme(
                                builders: {
                                  TargetPlatform.android:
                                      _NoTransitionsBuilder(),
                                  TargetPlatform.iOS: _NoTransitionsBuilder(),
                                },
                              ),
                      ),
                      home: const AuthWrapper(),
                      routes: {
                        '/login': (context) => const LoginScreen(),
                        '/signup': (context) => const SignupScreen(),
                        '/home': (context) => const HomeScreen(),
                        '/emergency': (context) => const EmergencyScreen(),
                        '/camera': (context) => const CameraScreen(),
                        '/settings': (context) => const SettingsScreen(),
                        '/customization': (context) =>
                            const CustomizationScreen(),
                        '/video_gallery': (context) =>
                            const VideoGalleryScreen(),
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}

class _NoTransitionsBuilder extends PageTransitionsBuilder {
  const _NoTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return child;
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  late Stream<User?> _authStateStream;

  @override
  void initState() {
    super.initState();
    _authStateStream = FirebaseAuth.instance.authStateChanges();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authStateStream,
      builder: (context, snapshot) {
        // Se estiver esperando o primeiro valor
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        // Se estiver logado
        if (snapshot.hasData) {
          return const HomeScreen();
        }
        // Se estiver deslogado
        return const LoginScreen();
      },
    );
  }
}
