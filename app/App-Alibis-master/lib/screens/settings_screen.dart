// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import '../main.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final User? _user = FirebaseAuth.instance.currentUser;
  late String _currentName;
  late String _currentEmail;
  String? _photoUrl;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _currentName = _user?.displayName ?? 'Usuário';
    _currentEmail = _user?.email ?? 'E-mail não disponível';
    _photoUrl = _profilePhotoUrl();
    _loadUserData();
  }

  String? _profilePhotoUrl() {
    final providerPhoto = _user?.photoURL?.trim();
    if (providerPhoto != null &&
        providerPhoto.isNotEmpty &&
        !providerPhoto.contains('alibis-pro.appspot.com')) {
      return providerPhoto;
    }
    return null;
  }

  Future<void> _loadUserData() async {
    if (_user != null) {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(_user.uid)
          .get();
      if (doc.exists) {
        final data = doc.data()!;
        if (mounted) {
          setState(() {
            final email = data['email']?.toString();
            if (email != null && email.isNotEmpty) {
              _currentEmail = email;
              final providerPhoto = _user.photoURL?.trim();
              _photoUrl =
                  providerPhoto != null &&
                      providerPhoto.isNotEmpty &&
                      !providerPhoto.contains('alibis-pro.appspot.com')
                  ? providerPhoto
                  : null;
            }
            if (data.containsKey('nome') && data['nome'] != null) {
              _currentName = data['nome'];
            }
          });
        }
      }
    }
  }

  // --- FUNÇÕES DE PERFIL E RASTREAMENTO ---

  Future<void> _updateProfile(String newName) async {
    setState(() => _isLoading = true);
    try {
      final trimmed = newName.trim();
      if (trimmed.isNotEmpty) {
        await _user?.updateDisplayName(trimmed);
        if (_user != null) {
          await FirebaseFirestore.instance
              .collection('users')
              .doc(_user.uid)
              .set({'nome': trimmed}, SetOptions(merge: true));
        }
        setState(() => _currentName = trimmed);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Perfil atualizado com sucesso!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao atualizar perfil: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // --- SEGURANÇA E AUTENTICAÇÃO ---

  Future<bool> _reauthenticate() async {
    final passwordController = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text('RE-AUTENTICAÇÃO', style: GoogleFonts.shareTech()),
        content: TextField(
          controller: passwordController,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Senha Atual',
            prefixIcon: Icon(Icons.lock),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CANCELAR'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                final credential = EmailAuthProvider.credential(
                  email: _user!.email!,
                  password: passwordController.text,
                );
                await _user.reauthenticateWithCredential(credential);
                if (context.mounted) Navigator.pop(context, true);
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Senha incorreta!'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            child: const Text('CONFIRMAR'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  // --- WIDGETS DE CONSTRUÇÃO ---

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text('AJUSTES', style: GoogleFonts.shareTech(letterSpacing: 2)),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Card de Perfil
                Card(
                  elevation: 0,
                  color: colorScheme.surfaceContainer,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: ListTile(
                    leading: GestureDetector(
                      onTap: () => _showExpandedPhoto(_photoUrl, _currentName),
                      child: CircleAvatar(
                        backgroundImage:
                            (_photoUrl != null && _photoUrl!.isNotEmpty)
                            ? NetworkImage(_photoUrl!)
                            : null,
                        child: (_photoUrl == null || _photoUrl!.isEmpty)
                            ? const Icon(Icons.person)
                            : null,
                      ),
                    ),
                    title: Text(
                      _currentName,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(_currentEmail),
                    trailing: IconButton(
                      icon: const Icon(Icons.edit),
                      onPressed: _showEditProfileDialog,
                    ),
                  ),
                ),

                const SizedBox(height: 24),
                Text(
                  'SEGURANÇA',
                  style: GoogleFonts.shareTech(
                    color: colorScheme.primary,
                    fontSize: 14,
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Alterar Senha'),
                  onTap: _showChangePasswordDialog,
                ),
                ListTile(
                  leading: const Icon(Icons.email_outlined),
                  title: const Text('Alterar E-mail'),
                  onTap: _showChangeEmailDialog,
                ),
                ListTile(
                  leading: const Icon(
                    Icons.person_outline,
                    color: Colors.green,
                  ),
                  title: const Text('Perfil da Ligação Fake'),
                  subtitle: const Text('Nome e foto mostrados na chamada'),
                  onTap: _showFakeCallProfileDialog,
                ),
                ListTile(
                  leading: const Icon(Icons.logout, color: Colors.orange),
                  title: const Text('Sair da Conta'),
                  onTap: _confirmLogout,
                ),
                const SizedBox(height: 32),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: colorScheme.error.withValues(alpha: 0.35),
                    ),
                    borderRadius: BorderRadius.circular(14),
                    color: colorScheme.errorContainer.withValues(alpha: 0.12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: colorScheme.error,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'ZONA DE PERIGO',
                            style: TextStyle(
                              color: colorScheme.error,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'A exclusão da conta é permanente e exige confirmação adicional.',
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                          onPressed: _confirmDeleteAccount,
                          icon: const Icon(Icons.delete_forever),
                          label: const Text('Excluir minha conta'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colorScheme.error,
                            side: BorderSide(
                              color: colorScheme.error.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  void _showExpandedPhoto(String? url, String name) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.black.withValues(alpha: 0.9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              title: Text(
                name,
                style: GoogleFonts.shareTech(color: Colors.white),
              ),
              leading: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            InteractiveViewer(
              child: (url != null && url.isNotEmpty)
                  ? Image.network(url, fit: BoxFit.contain)
                  : const Icon(Icons.person, size: 200, color: Colors.white54),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  // --- DIÁLOGOS DE EDICAO DE PERFIL ---

  void _showEditProfileDialog() {
    final controller = TextEditingController(text: _currentName);

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Text('EDITAR PERFIL', style: GoogleFonts.shareTech()),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 40,
                backgroundImage: (_photoUrl != null && _photoUrl!.isNotEmpty)
                    ? NetworkImage(_photoUrl!)
                    : null,
                child: (_photoUrl == null || _photoUrl!.isEmpty)
                    ? const Icon(Icons.person, size: 40)
                    : null,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                decoration: const InputDecoration(labelText: 'Nome Completo'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('CANCELAR'),
            ),
            ElevatedButton(
              onPressed: () {
                _updateProfile(controller.text);
                Navigator.pop(context);
              },
              child: const Text('SALVAR'),
            ),
          ],
        ),
      ),
    );
  }

  void _showChangeEmailDialog() {
    final controller = TextEditingController();
    final confirmationController = TextEditingController();
    final phraseController = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);
    var isChangingEmail = false;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('ALTERAR E-MAIL', style: GoogleFonts.shareTech()),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Você precisará confirmar o novo endereço pelo e-mail enviado pela Alibis. Até a confirmação, seu e-mail atual continua ativo.',
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: controller,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(
                    labelText: 'Novo e-mail',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmationController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Confirme o novo e-mail',
                    prefixIcon: Icon(Icons.mark_email_read_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Última etapa: digite ALTERAR no campo abaixo para confirmar.',
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: phraseController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Digite ALTERAR',
                    prefixIcon: Icon(Icons.edit_note),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isChangingEmail
                  ? null
                  : () => Navigator.pop(dialogContext),
              child: const Text('CANCELAR'),
            ),
            ElevatedButton(
              onPressed: isChangingEmail
                  ? null
                  : () async {
                      final newEmail = controller.text.trim();
                      final confirmedEmail = confirmationController.text.trim();
                      if (!RegExp(
                        r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                      ).hasMatch(newEmail)) {
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text('Informe um novo e-mail válido.'),
                          ),
                        );
                        return;
                      }
                      if (newEmail.toLowerCase() ==
                          _currentEmail.toLowerCase()) {
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text(
                              'O novo e-mail deve ser diferente do atual.',
                            ),
                          ),
                        );
                        return;
                      }
                      if (newEmail.toLowerCase() !=
                          confirmedEmail.toLowerCase()) {
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text('Os e-mails não conferem.'),
                          ),
                        );
                        return;
                      }
                      if (phraseController.text.trim().toUpperCase() !=
                          'ALTERAR') {
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text('Digite ALTERAR para confirmar.'),
                          ),
                        );
                        return;
                      }

                      setDialogState(() => isChangingEmail = true);
                      try {
                        if (!await _reauthenticate()) return;
                        await _user?.verifyBeforeUpdateEmail(newEmail);
                        if (!dialogContext.mounted) return;
                        Navigator.pop(dialogContext);
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Enviamos um link para confirmar o novo e-mail. O endereço atual só será alterado após a confirmação.',
                            ),
                            duration: Duration(seconds: 6),
                          ),
                        );
                      } on FirebaseAuthException catch (error) {
                        if (!dialogContext.mounted) return;
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              'Não foi possível iniciar a alteração do e-mail: ${error.message ?? error.code}.',
                            ),
                            backgroundColor: Colors.red,
                          ),
                        );
                      } finally {
                        if (dialogContext.mounted) {
                          setDialogState(() => isChangingEmail = false);
                        }
                      }
                    },
              child: isChangingEmail
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('CONTINUAR'),
            ),
          ],
        ),
      ),
    ).then((_) {
      Future<void>.delayed(const Duration(milliseconds: 350), () {
        controller.dispose();
        confirmationController.dispose();
        phraseController.dispose();
      });
    });
  }

  void _showFakeCallProfileDialog() {
    final controller = TextEditingController();
    String? photoPath;
    bool isLoadingPhoto = false;
    bool isProfileLoaded = false;

    Future<void> loadProfile(StateSetter setDialogState) async {
      final preferences = await SharedPreferences.getInstance();
      controller.text =
          preferences.getString('fake_call_caller_name')?.trim().isNotEmpty ==
              true
          ? preferences.getString('fake_call_caller_name')!.trim()
          : 'Mãe';
      photoPath = preferences.getString('fake_call_caller_photo');
      setDialogState(() {});
    }

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          if (!isProfileLoaded) {
            isProfileLoaded = true;
            loadProfile(setDialogState);
          }
          final hasPhoto =
              photoPath != null &&
              photoPath!.isNotEmpty &&
              File(photoPath!).existsSync();

          return AlertDialog(
            title: Text(
              'PERFIL DA LIGAÇÃO FAKE',
              style: GoogleFonts.shareTech(),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 48,
                  backgroundColor: const Color(0xFF263238),
                  backgroundImage: hasPhoto
                      ? FileImage(File(photoPath!))
                      : null,
                  child: !hasPhoto ? const Icon(Icons.person, size: 52) : null,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: isLoadingPhoto
                      ? null
                      : () async {
                          setDialogState(() => isLoadingPhoto = true);
                          final image = await ImagePicker().pickImage(
                            source: ImageSource.gallery,
                            imageQuality: 85,
                          );
                          if (image != null) {
                            photoPath = image.path;
                          }
                          setDialogState(() => isLoadingPhoto = false);
                        },
                  icon: isLoadingPhoto
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.photo_library_outlined),
                  label: const Text('ALTERAR FOTO'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  maxLength: 40,
                  decoration: const InputDecoration(
                    labelText: 'Nome exibido na chamada',
                    hintText: 'Ex: Trabalho, Segurança, Pai',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('CANCELAR'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final name = controller.text.trim();
                  if (name.isEmpty) return;
                  final preferences = await SharedPreferences.getInstance();
                  await preferences.setString('fake_call_caller_name', name);
                  if (photoPath != null) {
                    await preferences.setString(
                      'fake_call_caller_photo',
                      photoPath!,
                    );
                  }
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                  }
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Perfil da ligação fake atualizado.'),
                        backgroundColor: Colors.green,
                      ),
                    );
                  }
                },
                child: const Text('SALVAR'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showChangePasswordDialog() {
    final controller = TextEditingController();
    final confirmController = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);
    var obscurePassword = true;
    var obscureConfirmation = true;
    var isChangingPassword = false;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          return AlertDialog(
            title: Text('ALTERAR SENHA', style: GoogleFonts.shareTech()),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: controller,
                    obscureText: obscurePassword,
                    decoration: InputDecoration(
                      labelText: 'Nova senha',
                      helperText: 'Use pelo menos 8 caracteres.',
                      suffixIcon: IconButton(
                        tooltip: obscurePassword
                            ? 'Mostrar senha'
                            : 'Ocultar senha',
                        onPressed: () => setDialogState(
                          () => obscurePassword = !obscurePassword,
                        ),
                        icon: Icon(
                          obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (context, value, _) =>
                        _buildPasswordStrength(_passwordStrength(value.text)),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: confirmController,
                    obscureText: obscureConfirmation,
                    decoration: InputDecoration(
                      labelText: 'Confirmar nova senha',
                      suffixIcon: IconButton(
                        tooltip: obscureConfirmation
                            ? 'Mostrar confirmação'
                            : 'Ocultar confirmação',
                        onPressed: () => setDialogState(
                          () => obscureConfirmation = !obscureConfirmation,
                        ),
                        icon: Icon(
                          obscureConfirmation
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isChangingPassword
                    ? null
                    : () => Navigator.pop(dialogContext),
                child: const Text('CANCELAR'),
              ),
              ElevatedButton(
                onPressed: isChangingPassword
                    ? null
                    : () async {
                        if (controller.text.length < 8) {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'A nova senha precisa ter pelo menos 8 caracteres.',
                              ),
                            ),
                          );
                          return;
                        }
                        if (controller.text != confirmController.text) {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('As senhas não conferem.'),
                            ),
                          );
                          return;
                        }

                        setDialogState(() => isChangingPassword = true);
                        var passwordDialogClosed = false;
                        try {
                          if (!await _reauthenticate()) return;
                          await _user?.updatePassword(controller.text);
                          if (!dialogContext.mounted) return;
                          setDialogState(() => isChangingPassword = false);
                          passwordDialogClosed = true;
                          Navigator.pop(dialogContext);
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Senha alterada com sucesso.'),
                              backgroundColor: Colors.green,
                            ),
                          );
                        } on FirebaseAuthException catch (error) {
                          if (!dialogContext.mounted) return;
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                'Não foi possível alterar a senha: ${error.message ?? error.code}.',
                              ),
                              backgroundColor: Colors.red,
                            ),
                          );
                        } catch (error) {
                          if (!dialogContext.mounted) return;
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                'Não foi possível alterar a senha: $error',
                              ),
                              backgroundColor: Colors.red,
                            ),
                          );
                        } finally {
                          if (!passwordDialogClosed &&
                              dialogContext.mounted &&
                              (ModalRoute.of(dialogContext)?.isCurrent ??
                                  false)) {
                            setDialogState(() => isChangingPassword = false);
                          }
                        }
                      },
                child: isChangingPassword
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('ALTERAR'),
              ),
            ],
          );
        },
      ),
    ).then((_) {
      Future<void>.delayed(const Duration(milliseconds: 350), () {
        controller.dispose();
        confirmController.dispose();
      });
    });
  }

  _PasswordStrength _passwordStrength(String password) {
    if (password.isEmpty) return const _PasswordStrength(0, 'Digite uma senha');

    var score = 0;
    if (password.length >= 8) score++;
    if (password.length >= 12) score++;
    if (RegExp(r'[a-z]').hasMatch(password)) score++;
    if (RegExp(r'[A-Z]').hasMatch(password)) score++;
    if (RegExp(r'\d').hasMatch(password)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(password)) score++;

    if (password.length < 8 || score <= 2) {
      return const _PasswordStrength(1, 'Fraca');
    }
    if (score <= 4) return const _PasswordStrength(2, 'Média');
    return const _PasswordStrength(3, 'Forte');
  }

  Widget _buildPasswordStrength(_PasswordStrength strength) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = switch (strength.level) {
      0 => colorScheme.outline,
      1 => Colors.red,
      2 => Colors.orange,
      _ => Colors.green,
    };
    final bars = List<Widget>.generate(
      3,
      (index) => Expanded(
        child: Container(
          height: 5,
          margin: EdgeInsets.only(right: index == 2 ? 0 : 5),
          decoration: BoxDecoration(
            color: index < strength.level ? color : colorScheme.outlineVariant,
            borderRadius: BorderRadius.circular(5),
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: bars),
        const SizedBox(height: 6),
        Text(
          'Força da senha: ${strength.label}',
          style: TextStyle(color: color, fontSize: 12),
        ),
      ],
    );
  }

  void _confirmLogout() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('SAIR DA CONTA?'),
        content: const Text(
          'Você precisará entrar novamente para usar o aplicativo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('CANCELAR'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              await FirebaseAuth.instance.signOut();
              if (mounted) {
                navigatorKey.currentState?.pushNamedAndRemoveUntil(
                  '/login',
                  (route) => false,
                );
              }
            },
            child: const Text('SAIR'),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteAccount() {
    final confirmationController = TextEditingController();
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('EXCLUIR CONTA?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Esta ação é permanente e removerá todos os seus dados. Digite EXCLUIR para continuar.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: confirmationController,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Digite EXCLUIR'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('CANCELAR'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              if (confirmationController.text.trim().toUpperCase() !=
                  'EXCLUIR') {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Digite EXCLUIR para confirmar.'),
                  ),
                );
                return;
              }
              final authOk = await _reauthenticate();
              if (authOk) {
                await _user?.delete();
                if (mounted) {
                  navigatorKey.currentState?.pushNamedAndRemoveUntil(
                    '/login',
                    (route) => false,
                  );
                }
              }
            },
            child: const Text('EXCLUIR', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

class _PasswordStrength {
  const _PasswordStrength(this.level, this.label);

  final int level;
  final String label;
}
