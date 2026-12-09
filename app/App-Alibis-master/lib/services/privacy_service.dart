// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class PrivacyService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Adicionar um contato confiável por UID
  Future<void> addTrustedContact(String contactUid) async {
    final user = _auth.currentUser;
    if (user == null) return;

    await _firestore.collection('users').doc(user.uid).set({
      'trustedContacts': FieldValue.arrayUnion([contactUid])
    }, SetOptions(merge: true));
  }

  // Adicionar um contato confiável buscando pelo e-mail
  Future<bool> addTrustedContactByEmail(String email) async {
    final user = _auth.currentUser;
    if (user == null) return false;

    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail == user.email?.toLowerCase()) {
      throw Exception('Você não pode adicionar a si mesmo como contato confiável.');
    }

    final query = await _firestore
        .collection('users')
        .where('email', isEqualTo: cleanEmail)
        .limit(1)
        .get();

    if (query.docs.isEmpty) {
      throw Exception('Nenhum usuário encontrado com o e-mail "$cleanEmail".');
    }

    final targetUid = query.docs.first.id;
    await addTrustedContact(targetUid);
    return true;
  }

  // Remover um contato confiável
  Future<void> removeTrustedContact(String contactUid) async {
    final user = _auth.currentUser;
    if (user == null) return;

    await _firestore.collection('users').doc(user.uid).update({
      'trustedContacts': FieldValue.arrayRemove([contactUid])
    });
  }

  // Verificar se o usuário atual pode ver a localização de outro usuário
  Future<bool> canSeeLocation(String targetUid) async {
    final user = _auth.currentUser;
    if (user == null) return false;
    
    // Auto-visualização sempre permitida
    if (user.uid == targetUid) return true;

    final targetDoc = await _firestore.collection('users').doc(targetUid).get();
    if (!targetDoc.exists) return false;

    final List<dynamic> trustedContacts = targetDoc.data()?['trustedContacts'] ?? [];
    
    // Se o usuário atual está na lista de contatos confiáveis do alvo
    return trustedContacts.contains(user.uid);
  }

  // Alternar visibilidade global (opcional)
  Future<void> setLocationVisibility(bool isVisible) async {
    final user = _auth.currentUser;
    if (user == null) return;

    await _firestore.collection('users').doc(user.uid).update({
      'isLocationPublic': isVisible
    });
  }
}
