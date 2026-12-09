# Dicionário de dados do back-end Alibis

![Infográfico do dicionário de dados do back-end Alibis](assets/dicionario-dados-backend.svg)

## Arquitetura

O site usa o SDK Firebase diretamente no navegador. Não há API própria Node/Express. O Firebase Auth gerencia identidade e credenciais; o Cloud Firestore mantém o perfil e recebe os dados de localização publicados pelo aplicativo/dispositivo. O mapa consulta o Firestore em tempo real.

## Firebase Authentication

| Campo/propriedade | Tipo | Obrigatório | Descrição |
|---|---|---:|---|
| `uid` | string | Sim | ID único gerado pelo Firebase Auth; também é o ID esperado de `users/{uid}` no Firestore. |
| `email` | string ou `null` | Conforme provedor | Email associado à conta. |
| `displayName` | string ou `null` | Não | Nome de exibição do perfil. |
| `photoURL` | string ou `null` | Não | URL de foto retornada pelo provedor, como Google. O site atual só a exibe; não permite editar. |
| `emailVerified` | boolean | Sim | Indica se o Firebase marcou o email como verificado. |
| `providerData` | array | Sim | Provedores vinculados, por exemplo `password` ou `google.com`. |
| credencial/senha | gerenciada pelo Firebase | Conforme provedor | A senha nunca é lida nem gravada diretamente pelo site no Firestore. |

O acesso web oferece email/senha e Google. A reautenticação de contas Google usa um pop-up do Google; contas de email/senha usam a senha atual.

## Cloud Firestore: coleção `users`

Documento principal: `users/{uid}`. O `{uid}` é o identificador do Firebase Auth, não um campo duplicado obrigatório.

| Campo | Tipo esperado | Obrigatório | Origem e uso |
|---|---|---:|---|
| `email` | string | Sim para o perfil web | Criado no cadastro ou sincronizado no login Google; atualizado junto com a alteração do email. |
| `displayName` | string | Não | Nome do Firebase Auth, sincronizado no login Google e na manutenção. |
| `createdAt` | Firestore Timestamp | Na criação pelo site | Gravado com `serverTimestamp()` ao criar o perfil via email/senha ou primeiro login Google. |
| `role` | string | Na criação pelo site | Valor inicial `monitoring`. O site não implementa administração de papéis. |
| `latitude` | number ou string numérica | Conforme dispositivo | Latitude que o site tenta ler para o mapa. O site não a grava. |
| `longitude` | number ou string numérica | Conforme dispositivo | Longitude que o site tenta ler para o mapa. O site não a grava. |
| `last_update` | Timestamp, data, epoch ou string parseável | Não | Nome prioritário para o horário da localização. |
| `timestamp` | Timestamp, data, epoch ou string parseável | Não | Nome alternativo para o horário da localização. |
| `updatedAt` | Timestamp, data, epoch ou string parseável | Não | Terceiro nome alternativo aceito para o horário. |
| `last_location` / `lastLocation` / `location` | objeto ou string | Não | Formatos alternativos aceitos para coordenadas; objetos podem usar `latitude`/`longitude`, `lat`/`lng` ou `lat`/`lon`. Strings são interpretadas quando contêm dois números. |
| `photoURL` | string | Não; legado/integração externa | O site atual não escreve esse campo. A foto exibida vem de `currentUser.photoURL` do Firebase Auth. |

Os campos de localização são tolerados como formatos de integração, não como um esquema único garantido. O aplicativo ou dispositivo que escreve a localização deve manter o formato consistente. Se não houver horário dentro dos dados, o front-end usa o `updateTime` do documento Firestore como fallback; esse valor pode representar outra alteração no documento, não necessariamente o instante exato do GPS.

## Operações realizadas pelo site

| Operação | Firebase | Efeito nos dados |
|---|---|---|
| Cadastro por email | Auth `createUserWithEmailAndPassword`; Firestore `setDoc` | Cria a identidade e `users/{uid}` com `email`, `createdAt` e `role`. |
| Login Google | Auth `signInWithPopup`; Firestore `getDoc`, `setDoc` ou `updateDoc` | Cria o perfil se ausente; se existir, sincroniza `email` e `displayName`. |
| Login por senha | Auth `signInWithEmailAndPassword` | Não grava senha ou perfil no Firestore. |
| Recuperação de senha | Auth `sendPasswordResetEmail` | Solicita ao Firebase o envio do link por email. |
| Atualização de nome | Auth `updateProfile`; Firestore `updateDoc` | Atualiza `displayName` nos dois serviços. |
| Atualização de email | Auth `updateEmail`; Firestore `updateDoc` | Reautentica antes e sincroniza o email. |
| Atualização de senha | Auth `updatePassword` | Reautentica antes; a nova senha é gerenciada apenas pelo Auth. |
| Leitura do mapa | Firestore `onSnapshot` | Observa `users/{uid}`; se ausente, consulta por email com limite de um documento. Não escreve localização. |
| Exclusão de conta | Auth `deleteUser` | Exclui a identidade do Auth. O código atual não exclui explicitamente `users/{uid}` no Firestore. |
| Saída | Auth `signOut` | Encerra a sessão após confirmação na interface. |

## Outros serviços e limites

- O Leaflet e o OpenStreetMap renderizam o mapa; eles não armazenam dados de conta ou localização.
- `src/firebase.js` instancia Realtime Database (`getDatabase`), mas o rastreamento web atual lê Cloud Firestore.
- `database.rules.json` contém regras do Realtime Database (`auth != null`). Essas regras não definem as permissões do Cloud Firestore; as regras do Firestore são gerenciadas separadamente no Firebase.
- Firebase Hosting publica `dist`. O APK fica no GitHub Releases (`v1.0.2`) e é acessado por URL pública configurada em `VITE_APK_URL`; o binário não deve ser colocado em `public` no plano Spark.
- Localização e outros campos alimentados pelo app móvel/dispositivo dependem do formato usado por esse escritor externo. Este documento descreve apenas o que o site web lê e grava.
