// Copyright (c) 2026 Artur Borges de Carvalho (Borges-AC)
// Licensed under the Apache License, Version 2.0. See LICENSE file in the project root.

const firebaseErrorMessages = {
  'auth/account-exists-with-different-credential': 'Já existe uma conta com este email usando outro método de acesso.',
  'auth/app-not-authorized': 'Este aplicativo não está autorizado no projeto Firebase configurado.',
  'auth/cancelled-popup-request': 'Outra janela de acesso está aberta. Feche-a e tente novamente.',
  'auth/credential-already-in-use': 'Esta conta Google já está vinculada a outro usuário.',
  'auth/email-already-in-use': 'Este email já está cadastrado. Tente entrar ou recuperar sua senha.',
  'auth/invalid-api-key': 'A chave do Firebase está ausente ou inválida na configuração do site.',
  'auth/invalid-credential': 'Email ou senha incorretos. Confira os dados e tente novamente.',
  'auth/invalid-email': 'O email informado não é válido.',
  'auth/invalid-login-credentials': 'Email ou senha incorretos. Confira os dados e tente novamente.',
  'auth/network-request-failed': 'Não foi possível conectar. Verifique sua internet e tente novamente.',
  'auth/operation-not-allowed': 'Este método de acesso ainda não está habilitado.',
  'auth/popup-blocked': 'O navegador bloqueou a janela de acesso do Google. Permita pop-ups e tente novamente.',
  'auth/popup-closed-by-user': 'A janela de acesso foi fechada antes de concluir o login.',
  'auth/requires-recent-login': 'Por segurança, entre novamente na conta antes de fazer essa alteração.',
  'auth/too-many-requests': 'Muitas tentativas em pouco tempo. Aguarde alguns minutos e tente novamente.',
  'auth/unauthorized-domain': 'Este endereço não está autorizado no Firebase. Adicione localhost em Authentication > Configurações > Domínios autorizados.',
  'auth/user-disabled': 'Esta conta foi desativada. Entre em contato com o suporte.',
  'auth/user-not-found': 'Não encontramos uma conta com este email.',
  'auth/weak-password': 'A senha precisa ter pelo menos 8 caracteres.',
  'auth/wrong-password': 'Senha incorreta. Confira e tente novamente.',
  'permission-denied': 'Você não tem permissão para realizar esta ação.',
  unavailable: 'O serviço está temporariamente indisponível. Tente novamente em instantes.'
}

export function getFirebaseErrorMessage(error, fallback) {
  if (error?.code && firebaseErrorMessages[error.code]) {
    return firebaseErrorMessages[error.code]
  }

  if (error instanceof Error && !error.code) {
    return error.message
  }

  return fallback
}