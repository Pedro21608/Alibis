// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'dart:io';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

class StorageService {
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final ImagePicker _picker = ImagePicker();

  Future<String?> pickAndUploadProfilePhoto() async {
    final user = _auth.currentUser;
    if (user == null) return null;

    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 75,
      );

      if (image == null) return null;

      File file = File(image.path);
      // Use a new object for each upload so the image provider cannot reuse a
      // cached response for the previous profile photo.
      String fileName =
          'profile_${user.uid}_${DateTime.now().millisecondsSinceEpoch}.jpg';

      // Upload para o Firebase Storage
      Reference ref = _storage.ref().child(
        'users/${user.uid}/profile/$fileName',
      );

      // Metadata para forçar content type e evitar cache excessivo se necessário
      SettableMetadata metadata = SettableMetadata(contentType: 'image/jpeg');

      UploadTask uploadTask = ref.putFile(file, metadata);

      TaskSnapshot snapshot = await uploadTask;
      String downloadUrl = await snapshot.ref.getDownloadURL();

      // Atualiza o perfil no Firebase Auth
      await user.updatePhotoURL(downloadUrl);
      await user.reload();

      // Atualiza o documento no Firestore (usando set com merge)
      await _firestore.collection('users').doc(user.uid).set({
        'photoUrl': downloadUrl,
      }, SetOptions(merge: true));

      debugPrint('Foto de perfil atualizada: $downloadUrl');
      return downloadUrl;
    } catch (e) {
      debugPrint('Erro no upload da foto: $e');
      rethrow;
    }
  }

  Future<String?> uploadVideo(String filePath) async {
    final user = _auth.currentUser;
    if (user == null) return null;

    File file = File(filePath);
    String fileName = 'video_${DateTime.now().millisecondsSinceEpoch}.mp4';

    try {
      // Upload para o Firebase Storage
      Reference ref = _storage.ref().child(
        'users/${user.uid}/videos/$fileName',
      );
      UploadTask uploadTask = ref.putFile(file);

      TaskSnapshot snapshot = await uploadTask;
      String downloadUrl = await snapshot.ref.getDownloadURL();

      // Salva a referência no Firestore
      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('videos')
          .add({
            'url': downloadUrl,
            'name': fileName,
            'timestamp': FieldValue.serverTimestamp(),
          });

      debugPrint('Upload concluído: $downloadUrl');
      return downloadUrl;
    } catch (e) {
      debugPrint('Erro no upload: $e');
      return null;
    }
  }
}
