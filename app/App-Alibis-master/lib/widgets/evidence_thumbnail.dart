// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'dart:io';

import 'package:flutter/material.dart';

import '../services/evidence_conversion_service.dart';

class EvidenceThumbnail extends StatelessWidget {
  final String url;
  final String evidenceId;
  final bool isAvi;
  final double iconSize;

  const EvidenceThumbnail({
    super.key,
    required this.url,
    required this.evidenceId,
    required this.isAvi,
    this.iconSize = 34,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<File>(
      future: EvidenceConversionService().createThumbnail(
        url: url,
        evidenceId: evidenceId,
        isAvi: isAvi,
      ),
      builder: (context, snapshot) {
        final image = snapshot.hasData
            ? Image.file(
                snapshot.data!,
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.cover,
              )
            : Container(
                color: theme.colorScheme.primary.withValues(alpha: 0.12),
                child: Icon(
                  snapshot.hasError
                      ? Icons.video_file_outlined
                      : Icons.hourglass_top,
                  size: iconSize,
                  color: theme.colorScheme.primary,
                ),
              );

        return Stack(
          fit: StackFit.expand,
          children: [
            image,
            Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.52),
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    Icons.play_arrow,
                    color: Colors.white,
                    size: iconSize * 0.7,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
