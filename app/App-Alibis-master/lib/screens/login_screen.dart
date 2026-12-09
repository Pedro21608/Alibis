// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../services/notification_service.dart';
import '../services/firebase_error_localizer.dart';
import 'dart:math' as math;

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;

  Future<void> _loginWithGoogle() async {
    setState(() => _isLoading = true);

    try {
      final googleSignIn = GoogleSignIn(scopes: const ['email', 'profile']);
      await googleSignIn.signOut();
      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) return;

      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      final userCredential = await FirebaseAuth.instance.signInWithCredential(
        credential,
      );
      final user = userCredential.user;

      if (user != null) {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'uid': user.uid,
          'nome': user.displayName ?? 'Usuário',
          'email': user.email ?? googleUser.email,
          'photoUrl': user.photoURL,
          'trustedContacts': FieldValue.arrayUnion([]),
          'createdAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      NotificationService.updateToken();
      if (mounted) {
        _showSnackBar('Login com Google realizado com sucesso!', Colors.green);
        await Future<void>.delayed(const Duration(milliseconds: 400));
        if (mounted) Navigator.pushReplacementNamed(context, '/home');
      }
    } on FirebaseAuthException catch (e) {
      _showSnackBar(localizeFirebaseAuthError(e.code), Colors.red);
    } catch (e) {
      debugPrint('Erro no login com Google: $e');
      if (mounted) {
        final message = e.toString().toLowerCase();
        final detail =
            message.contains('sign_in_failed') ||
                message.contains('apiexception')
            ? 'Falha na configuração do Google neste dispositivo.'
            : 'Não foi possível entrar com o Google.';
        _showSnackBar(detail, Colors.red);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  bool _isValidEmail(String email) {
    final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
    if (!emailRegex.hasMatch(email)) return false;

    // Bloqueio de domínios indesejados
    final domain = email.split('@').last.toLowerCase();
    if (domain.contains('calasuaboca') || domain == 'teste.com') return false;

    return true;
  }

  Future<void> _login() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      _showSnackBar('Preencha todos os campos', Colors.orange);
      return;
    }

    if (!_isValidEmail(email)) {
      _showSnackBar(
        'E-mail inválido. Use um formato como @gmail.com',
        Colors.red,
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      // Atualizar Token de Notificação após login (sem travar a navegação)
      NotificationService.updateToken();

      if (mounted) {
        _showSnackBar('Login realizado com sucesso!', Colors.green);
        await Future<void>.delayed(const Duration(milliseconds: 400));
        if (mounted) Navigator.pushReplacementNamed(context, '/home');
      }
    } on FirebaseAuthException catch (e) {
      _showSnackBar(localizeFirebaseAuthError(e.code), Colors.red);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !_isValidEmail(email)) {
      _showSnackBar(
        'Informe um e-mail válido para recuperar a senha',
        Colors.orange,
      );
      return;
    }

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      _showSnackBar('Link de recuperação enviado para $email', Colors.green);
    } on FirebaseAuthException catch (e) {
      _showSnackBar(localizeFirebaseAuthError(e.code), Colors.red);
    }
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: color));
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: Stack(
        children: [
          // Background Image (Triqueta)
          Positioned(
            bottom: -size.height * 0.1,
            left: -size.width * 0.25,
            child: IgnorePointer(
              child: Transform.rotate(
                angle: -20 * math.pi / 180,
                child: Opacity(
                  opacity: 0.15,
                  child: Image.asset(
                    'assets/images/logo.png',
                    height: size.height * 0.65,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 30),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'ALIBIS',
                    style: GoogleFonts.righteous(
                      fontSize: 64,
                      color: colorScheme.primary,
                      letterSpacing: 4,
                    ),
                  ),
                  const SizedBox(height: 40),
                  Container(
                    padding: const EdgeInsets.all(25),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.1),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Seja bem vindo',
                          style: GoogleFonts.shareTech(
                            fontSize: 32,
                            color: colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 25),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: OutlinedButton.icon(
                            onPressed: _isLoading ? null : _loginWithGoogle,
                            icon: const _GoogleLogo(),
                            label: Text(
                              'Continuar com o Google',
                              style: GoogleFonts.inter(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: colorScheme.onSurface,
                              side: BorderSide(
                                color: colorScheme.outline.withValues(
                                  alpha: 0.6,
                                ),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: Divider(color: colorScheme.outlineVariant),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: Text(
                                'ou',
                                style: GoogleFonts.inter(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Divider(color: colorScheme.outlineVariant),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        _buildField('E-mail', _emailController, colorScheme),
                        _buildEmailSuggestions(_emailController, colorScheme),
                        const SizedBox(height: 15),
                        _buildField(
                          'Senha',
                          _passwordController,
                          colorScheme,
                          isPassword: true,
                          obscure: _obscurePassword,
                          onToggle: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                        const SizedBox(height: 25),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: TextButton(
                                onPressed: _resetPassword,
                                child: Text(
                                  'Esqueceu a senha?',
                                  style: GoogleFonts.shareTech(
                                    color: colorScheme.primary.withValues(
                                      alpha: 0.7,
                                    ),
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                            Flexible(
                              child: TextButton(
                                onPressed: () =>
                                    Navigator.pushNamed(context, '/signup'),
                                child: Text(
                                  'Não possui conta? Criar conta',
                                  textAlign: TextAlign.end,
                                  style: GoogleFonts.shareTech(
                                    color: colorScheme.primary,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 60),
                  _buildButton('ENTRAR', _isLoading, _login, colorScheme),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildField(
    String hint,
    TextEditingController controller,
    ColorScheme colorScheme, {
    bool isPassword = false,
    bool obscure = false,
    VoidCallback? onToggle,
  }) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: colorScheme.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 15),
      child: TextField(
        controller: controller,
        obscureText: isPassword ? obscure : false,
        textAlignVertical: TextAlignVertical.center,
        style: GoogleFonts.shareTech(fontSize: 16),
        decoration: InputDecoration(
          border: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.zero,
          hintText: hint,
          hintStyle: GoogleFonts.shareTech(
            color: colorScheme.primary.withValues(alpha: 0.3),
          ),
          suffixIcon: isPassword && onToggle != null
              ? IconButton(
                  icon: Icon(
                    obscure ? Icons.visibility : Icons.visibility_off,
                    size: 20,
                    color: colorScheme.primary.withValues(alpha: 0.5),
                  ),
                  onPressed: onToggle,
                )
              : null,
        ),
      ),
    );
  }

  Widget _buildEmailSuggestions(
    TextEditingController controller,
    ColorScheme colorScheme,
  ) {
    final domains = [
      '@gmail.com',
      '@hotmail.com',
      '@outlook.com',
      '@yahoo.com',
    ];
    return ListenableBuilder(
      listenable: controller,
      builder: (context, child) {
        final text = controller.text;
        if (text.isEmpty || text.contains('@')) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(top: 8.0),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: domains.map((domain) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: InkWell(
                    onTap: () {
                      controller.text = text + domain;
                      controller.selection = TextSelection.fromPosition(
                        TextPosition(offset: controller.text.length),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: colorScheme.primary.withValues(alpha: 0.2),
                        ),
                      ),
                      child: Text(
                        domain,
                        style: GoogleFonts.shareTech(
                          color: colorScheme.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        );
      },
    );
  }

  Widget _buildButton(
    String label,
    bool loading,
    VoidCallback onTap,
    ColorScheme colorScheme,
  ) {
    return SizedBox(
      width: double.infinity,
      height: 60,
      child: ElevatedButton(
        onPressed: loading ? null : onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 4,
        ),
        child: loading
            ? CircularProgressIndicator(color: colorScheme.onPrimary)
            : Text(
                label,
                style: GoogleFonts.shareTech(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                ),
              ),
      ),
    );
  }
}

class _GoogleLogo extends StatelessWidget {
  const _GoogleLogo();

  @override
  Widget build(BuildContext context) {
    return Text(
      'G',
      style: GoogleFonts.inter(
        color: const Color(0xFF4285F4),
        fontSize: 22,
        fontWeight: FontWeight.w800,
      ),
    );
  }
}
