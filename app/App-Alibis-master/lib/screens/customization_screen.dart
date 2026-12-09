// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';

class CustomizationScreen extends StatefulWidget {
  const CustomizationScreen({super.key});

  @override
  State<CustomizationScreen> createState() => _CustomizationScreenState();
}

class _CustomizationScreenState extends State<CustomizationScreen> {
  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final preferences = await SharedPreferences.getInstance();
    animationsNotifier.value =
        preferences.getBool('interface_animations') ?? true;
    highContrastNotifier.value = preferences.getBool('high_contrast') ?? false;
  }

  Future<void> _setPreference(
    String key,
    bool value,
    ValueNotifier<bool> notifier,
  ) async {
    notifier.value = value;
    if (mounted) setState(() {});
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(key, value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'CUSTOMIZAR',
          style: GoogleFonts.shareTech(letterSpacing: 2),
        ),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          _buildSectionTitle(context, 'TEMA DO SISTEMA'),
          const SizedBox(height: 16),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: themeNotifier,
            builder: (context, currentMode, _) {
              return SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.light,
                    icon: Icon(Icons.light_mode),
                    label: Text('Claro'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    icon: Icon(Icons.dark_mode),
                    label: Text('Escuro'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.system,
                    icon: Icon(Icons.settings_brightness),
                    label: Text('Auto'),
                  ),
                ],
                selected: {currentMode},
                onSelectionChanged: (Set<ThemeMode> newSelection) {
                  themeNotifier.value = newSelection.first;
                },
              );
            },
          ),

          const SizedBox(height: 32),
          _buildSectionTitle(context, 'COR DE DESTAQUE'),
          const SizedBox(height: 16),
          Wrap(
            spacing: 20,
            runSpacing: 20,
            children: [
              _buildColorOption(context, const Color(0xFF074E74), 'Padrão'),
              _buildColorOption(context, const Color(0xFF673AB7), 'Roxo'),
              _buildColorOption(context, const Color(0xFF009688), 'Esmeralda'),
              _buildColorOption(context, const Color(0xFFFF9800), 'Âmbar'),
              _buildColorOption(context, const Color(0xFFE91E63), 'Rosa'),
              _buildColorOption(context, const Color(0xFF2196F3), 'Céu'),
            ],
          ),

          const SizedBox(height: 40),
          _buildSectionTitle(context, 'PREFERÊNCIAS VISUAIS'),
          const SizedBox(height: 16),
          _buildOptionTile(
            context,
            'Animações de Interface',
            'Suaviza transições entre telas',
            Icons.auto_awesome,
            animationsNotifier.value,
            (value) => _setPreference(
              'interface_animations',
              value,
              animationsNotifier,
            ),
          ),
          _buildOptionTile(
            context,
            'Modo de Alto Contraste',
            'Melhora a visibilidade de textos',
            Icons.contrast,
            highContrastNotifier.value,
            (value) =>
                _setPreference('high_contrast', value, highContrastNotifier),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(BuildContext context, String title) {
    return Text(
      title,
      style: GoogleFonts.shareTech(
        fontSize: 14,
        letterSpacing: 1.5,
        color: Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _buildColorOption(BuildContext context, Color color, String name) {
    return ValueListenableBuilder<Color>(
      valueListenable: colorNotifier,
      builder: (context, currentColor, _) {
        final isSelected = currentColor == color;
        return GestureDetector(
          onTap: () => colorNotifier.value = color,
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: 55,
                height: 55,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? Colors.white : Colors.transparent,
                    width: 3,
                  ),
                  boxShadow: [
                    if (isSelected)
                      BoxShadow(
                        color: color.withValues(alpha: 0.4),
                        blurRadius: 10,
                        spreadRadius: 2,
                      ),
                  ],
                ),
                child: isSelected
                    ? const Icon(Icons.check, color: Colors.white)
                    : null,
              ),
              const SizedBox(height: 8),
              Text(
                name,
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildOptionTile(
    BuildContext context,
    String title,
    String subtitle,
    IconData icon,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(title, style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: GoogleFonts.inter(fontSize: 12)),
      trailing: Switch(value: value, onChanged: onChanged),
    );
  }
}
