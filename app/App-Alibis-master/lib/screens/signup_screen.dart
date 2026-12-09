// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:math' as math;
import '../services/notification_service.dart';
import '../services/firebase_error_localizer.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  double _strength = 0;
  String _strengthText = '';
  Color _strengthColor = Colors.transparent;

  @override
  void initState() {
    super.initState();
    _passwordController.addListener(_checkPasswordStrength);
  }

  @override
  void dispose() {
    _passwordController.removeListener(_checkPasswordStrength);
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _checkPasswordStrength() {
    String password = _passwordController.text;
    if (password.isEmpty) {
      setState(() {
        _strength = 0;
        _strengthText = '';
      });
      return;
    }

    double strength = 0;
    if (password.length >= 6) strength += 0.2;
    if (password.length >= 10) strength += 0.2;
    if (RegExp(r'[A-Z]').hasMatch(password)) strength += 0.2;
    if (RegExp(r'[0-9]').hasMatch(password)) strength += 0.2;
    if (RegExp(r'[!@#$%^&*(),.?":{}|<>]').hasMatch(password)) strength += 0.2;

    setState(() {
      _strength = strength;
      if (strength <= 0.2) {
        _strengthText = 'Muito Fraca';
        _strengthColor = Colors.red;
      } else if (strength <= 0.4) {
        _strengthText = 'Fraca';
        _strengthColor = Colors.orange;
      } else if (strength <= 0.6) {
        _strengthText = 'Razoável';
        _strengthColor = Colors.yellow[700]!;
      } else if (strength <= 0.8) {
        _strengthText = 'Boa';
        _strengthColor = Colors.blue;
      } else {
        _strengthText = 'Excelente';
        _strengthColor = Colors.green;
      }
    });
  }

  bool _isValidEmail(String email) {
    // Regex básica para e-mail
    final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
    if (!emailRegex.hasMatch(email)) return false;

    // Bloqueio de domínios estranhos (exemplo solicitado)
    final blockedDomains = ['calasuaboca.com', 'teste.com', 'lixo.com'];
    final domain = email.split('@').last.toLowerCase();
    if (blockedDomains.contains(domain)) return false;

    return true;
  }

  Future<void> _handleSignup() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirm = _confirmPasswordController.text;

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      _showSnackBar('Preencha todos os campos', Colors.orange);
      return;
    }

    if (!_isValidEmail(email)) {
      _showSnackBar(
        'Por favor, use um e-mail válido (ex: @gmail.com)',
        Colors.red,
      );
      return;
    }

    if (password.length < 6) {
      _showSnackBar('A senha deve ter no mínimo 6 caracteres', Colors.orange);
      return;
    }

    if (password != confirm) {
      _showSnackBar('As senhas não coincidem', Colors.red);
      return;
    }

    setState(() => _isLoading = true);

    try {
      UserCredential userCredential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(email: email, password: password);

      if (userCredential.user != null) {
        await userCredential.user!.updateDisplayName(name);

        // Criar documento do usuário no Firestore com foto padrão
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userCredential.user!.uid)
            .set({
              'uid': userCredential.user!.uid,
              'nome': name,
              'email': email,
              'latitude': -23.5505,
              'longitude': -46.6333,
              'is_sos_active': false,
              'createdAt': FieldValue.serverTimestamp(),
              'trustedContacts': [],
            });

        // Atualizar Token de Notificação após cadastro (sem travar)
        NotificationService.updateToken();
      }

      if (mounted) {
        _showSnackBar('Conta criada com sucesso!', Colors.green);
        Navigator.pop(context);
      }
    } on FirebaseAuthException catch (e) {
      _showSnackBar(localizeFirebaseAuthError(e.code), Colors.red);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: colorScheme.primary),
      ),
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
                  const SizedBox(height: 60), // Space for AppBar
                  Text(
                    'ALIBIS',
                    style: GoogleFonts.righteous(
                      fontSize: 54,
                      color: colorScheme.primary,
                      letterSpacing: 4,
                    ),
                  ),
                  const SizedBox(height: 30),
                  Container(
                    padding: const EdgeInsets.all(25),
                    decoration: BoxDecoration(
                      color: colorScheme
                          .surfaceContainer, // Usando surfaceContainer para consistência com Login
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Criar conta',
                          style: GoogleFonts.shareTech(
                            fontSize: 32,
                            color: colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 25),
                        _buildField(
                          'Nome Completo',
                          _nameController,
                          colorScheme,
                        ),
                        const SizedBox(height: 12),
                        _buildField('E-mail', _emailController, colorScheme),
                        _buildEmailSuggestions(_emailController, colorScheme),
                        const SizedBox(height: 12),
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
                        if (_passwordController.text.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: LinearProgressIndicator(
                                  value: _strength,
                                  backgroundColor: colorScheme.primary
                                      .withValues(alpha: 0.1),
                                  color: _strengthColor,
                                  minHeight: 4,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                _strengthText,
                                style: GoogleFonts.shareTech(
                                  fontSize: 12,
                                  color: _strengthColor,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 12),
                        _buildField(
                          'Confirmar Senha',
                          _confirmPasswordController,
                          colorScheme,
                          isPassword: true,
                          obscure: _obscurePassword,
                        ),
                        const SizedBox(height: 25),
                        Center(
                          child: TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: Text(
                              'Já possui uma conta? Entrar',
                              style: GoogleFonts.shareTech(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 40),
                  _buildButton(
                    'CADASTRAR',
                    _isLoading,
                    _handleSignup,
                    colorScheme,
                  ),
                  const SizedBox(height: 20),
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
