# Dicionário de dados do front-end Alibis

Este documento descreve os dados mantidos pela interface web, sua origem, finalidade e persistência. A aplicação é React + Vite; os estados abaixo são locais ao navegador, salvo quando indicado.

![Infográfico do dicionário de dados do front-end Alibis](assets/dicionario-dados-frontend.svg)

## Composição da interface

| Área | Componente | Responsabilidade |
|---|---|---|
| Página inicial | `src/App.jsx` | Apresentação do produto, acesso, cadastro, recuperação de senha, download, acessibilidade e navegação ao painel. |
| Painel | `src/TrackingPage.jsx` | Resumo do usuário, mapa, manutenção recolhível, confirmação de alterações, exclusão e saída. |
| Mapa | `src/MapTracker.jsx` | Observa dados de localização no Firestore e atualiza o mapa Leaflet. |
| Firebase | `src/firebase.js` | Inicializa Authentication, Firestore e Realtime Database. |

## Autenticação e sessão

| Dado | Tipo | Origem/finalidade | Persistência |
|---|---|---|---|
| `authEmail` | string | Email digitado para entrar, criar conta ou recuperar senha. No cadastro, oferece sugestões de domínios comuns. | Estado temporário do formulário. |
| `authPassword` | string | Senha digitada no login ou cadastro. | Estado temporário; enviada ao Firebase Auth, não salva pelo front-end. |
| `confirmPassword` | string | Confirmação da senha durante o cadastro. | Estado temporário. |
| `authMode` | `login \| signup \| reset` | Define o formulário de acesso, cadastro ou recuperação. | Estado temporário. |
| `currentUser` | Firebase User ou `null` | Sessão observada por `onAuthStateChanged`; pode usar email/senha ou Google. | Sessão gerenciada pelo Firebase Auth. |
| `redirectToTracking` | boolean | Controla a exibição do painel depois do login. | Estado temporário. |
| `authError` / `resetMessage` | string | Mensagens de erro de acesso e confirmação do envio de recuperação. | Estado temporário. |
| `authLoading` / `resetLoading` | boolean | Indica operações de autenticação ou recuperação em andamento. | Estado temporário. |
| `showPassword` / `showConfirmPassword` | boolean | Controla a visibilidade dos campos de senha no cadastro e login. | Estado temporário. |

O cadastro exige pelo menos 8 caracteres, um número e um caractere especial. A confirmação deve coincidir. O indicador `Fraca`, `Média` ou `Forte` é calculado no front-end e não é persistido.

## Perfil e manutenção da conta

| Dado | Tipo | Origem/finalidade | Persistência |
|---|---|---|---|
| `profileName` | string | Nome exibido; usa `displayName` do Firebase Auth e pode recorrer ao email. | Estado derivado da sessão. |
| `profilePhotoUrl` | string | `photoURL` fornecida pelo Firebase Auth/Google. A interface apenas exibe a foto, sem permitir troca. | Não editado pelo site. |
| `newEmail` | string | Email proposto para a conta. | Temporário até confirmar e salvar. |
| `newDisplayName` | string | Nome proposto para a conta. | Temporário até confirmar e salvar. |
| `newPassword` | string | Nova senha. Precisa cumprir os três critérios de força. | Estado temporário; enviada ao Firebase Auth após confirmação. |
| `newPasswordConfirmation` | string | Confirmação da nova senha; precisa coincidir com `newPassword`. | Estado temporário. |
| `currentPassword` | string | Senha atual para reautenticar contas de email/senha. Contas Google reautenticam pelo pop-up Google. | Estado temporário. |
| `confirmChanges` | boolean | Confirma que a pessoa revisou as alterações antes de salvar. | Estado temporário. |
| `accountMessage` / `accountError` | string | Resultado da atualização, exclusão ou sincronização do perfil. | Estado temporário. |
| `accountLoading` | boolean | Indica atualização ou exclusão em andamento. | Estado temporário. |
| `showMaintenance` | boolean | Abre ou recolhe a seção de manutenção do painel. | Estado temporário. |
| `showNewPassword` / `showNewPasswordConfirmation` | boolean | Controla a visibilidade dos campos da nova senha. | Estado temporário. |
| `showDeleteConfirmation` | boolean | Mostra a confirmação de exclusão. | Estado temporário. |
| `deleteConfirmation` | string | Texto digitado para confirmar exclusão; deve ser exatamente `EXCLUIR`. | Estado temporário. |
| `showSignOutConfirmation` / `signOutLoading` | boolean | Controla o diálogo visual de saída e seu estado de processamento. | Estado temporário. |

O email e o nome são sincronizados com Firebase Auth/Firestore quando alterados. A senha é atualizada apenas no Firebase Auth. A foto do Google é somente leitura nesta interface.

## Rastreamento

| Dado | Tipo | Origem/finalidade | Persistência |
|---|---|---|---|
| `user` | Firebase User ou `null` | Usuário observado pelo `MapTracker`. | Sessão do Firebase Auth. |
| `location` | objeto ou `null` | Coordenadas e horário já parseados para exibição no mapa. | Snapshot do Firestore em memória. |
| `location.latitude` | number | Latitude convertida do documento de localização. | Dado lido do Firestore. |
| `location.longitude` | number | Longitude convertida do documento de localização. | Dado lido do Firestore. |
| `location.timestamp` | Date ou `null` | Horário convertido de `last_update`, `timestamp`, `updatedAt` ou, como fallback, do `updateTime` do documento. | Dado lido do Firestore. |
| `loading` | boolean | Carregamento inicial da consulta de localização. | Estado temporário. |
| `error` | string | Mensagem localizada de erro de leitura. | Estado temporário. |
| `debugInfo` | objeto ou `null` | Fonte, ID e conteúdo recebido do Firestore para diagnóstico quando não há coordenadas válidas. | Estado temporário; não é gravado pelo site. |

A interface tenta primeiro `users/{uid}` e, se esse documento não existir, consulta `users` pelo email. O marcador é atualizado em tempo real por snapshot. O rótulo visual `Online` está fixo na interface e não representa um heartbeat validado pelo site.

## Preferências e acessibilidade

| Dado | Tipo | Origem/finalidade | Persistência |
|---|---|---|---|
| `theme` | `light \| dark` | Tema visual escolhido ou inferido da preferência do sistema. | `localStorage` na chave `theme`. |
| `easyMode` | boolean | Ativa o modo de leitura facilitada. | `localStorage` na chave `easyMode`. |
| `speechSupported` | boolean | Indica suporte do navegador a `speechSynthesis`. | Detectado em tempo de execução. |
| `isReading` | boolean | Estado da leitura de voz. | Estado temporário. |
| `showAccessibilityPanel` | boolean | Abre ou fecha os controles de acessibilidade. | Estado temporário. |
| `speechProgress` | number | Progresso da leitura entre 0 e 1. | Estado temporário. |
| `currentSpeechTime` / `totalSpeechTime` | number | Tempos estimados/atuais da leitura em segundos. | Estado temporário. |
| `feedbackVisible` / `feedbackType` | boolean / `success \| error` | Controla o aviso visual e sonoro de ações. | Estado temporário. |

## Downloads e dados derivados

- `apkDownloadUrl` é resolvido de `VITE_APK_URL`; o valor atual aponta para a release GitHub `v1.0.2` (`alibis.apk`). O binário não é incluído no Firebase Hosting.
- `getPasswordStrength(password)` calcula os três critérios localmente; nenhuma senha é armazenada no Firestore pelo site.
- `emailDomains` contém apenas sugestões de preenchimento; não restringe os provedores de email aceitos.
- `settingsTab` existe no estado do `App` e é repassado ao painel, mas não controla uma aba visível na implementação atual.
