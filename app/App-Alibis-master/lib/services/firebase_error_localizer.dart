// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
String localizeFirebaseAuthError(String code) {
  const messages = <String, String>{
    'invalid-email': 'O e-mail informado é inválido.',
    'user-not-found': 'Não existe uma conta com este e-mail.',
    'wrong-password': 'A senha está incorreta.',
    'invalid-credential': 'E-mail ou senha incorretos.',
    'invalid-login-credentials': 'E-mail ou senha incorretos.',
    'user-disabled': 'Esta conta foi desativada.',
    'email-already-in-use': 'Este e-mail já está sendo usado.',
    'weak-password': 'A senha é muito fraca. Use pelo menos 6 caracteres.',
    'operation-not-allowed': 'Este método de acesso não está disponível.',
    'too-many-requests': 'Muitas tentativas. Aguarde um pouco e tente novamente.',
    'network-request-failed': 'Não foi possível conectar. Verifique sua internet.',
    'requires-recent-login': 'Faça login novamente para realizar esta ação.',
  };

  return messages[code] ?? 'Não foi possível concluir a operação. Tente novamente.';
}
