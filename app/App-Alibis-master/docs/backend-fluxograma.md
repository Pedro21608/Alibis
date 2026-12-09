# Fluxograma detalhado do backend do Alibis

Este documento descreve o backend atualmente implementado no aplicativo. A
arquitetura é **serverless**: não existe uma API REST própria; o aplicativo
Flutter acessa diretamente os serviços Firebase e os serviços nativos do
dispositivo.

**Fluxograma em imagem:** [backend-fluxograma.png](backend-fluxograma.png)  
**Versão vetorial:** [backend-fluxograma.svg](backend-fluxograma.svg)

![Fluxograma backend do app Alibis](backend-fluxograma.png)

### Como enviar sem perder qualidade no WhatsApp

O arquivo SVG é vetorial e não perde qualidade ao ampliar. Não use
**Copiar/Colar** nem envie uma captura de tela, pois o WhatsApp converte e
comprime esse conteúdo. Para preservar a imagem:

1. Abra `backend-fluxograma.svg` no navegador.
2. No WhatsApp, escolha **Anexar → Documento/Arquivo**, e não
   **Galeria/Fotos**.
3. Selecione o arquivo SVG e envie-o como documento.

Se for necessário enviar como foto, use `backend-fluxograma.png` e
selecione **HD** antes de enviar. Ainda assim, enviar o SVG como documento é a
opção que preserva a qualidade original.

## Fluxograma operacional principal

Este é o fluxo visual de causa e consequência do aplicativo. Cada losango
representa uma decisão; as setas identificadas com **Sim** e **Não** mostram
qual caminho é executado em seguida.

```mermaid
flowchart TD
    INICIO([INÍCIO]) --> INIT[Inicializar Flutter e Firebase]
    INIT --> SESSION{Existe sessão autenticada?}

    SESSION -->|Não| LOGIN[Exibir tela de login]
    LOGIN --> LOGIN_INPUT[Entrar com e-mail/senha ou Google]
    LOGIN_INPUT --> LOGIN_VALID{Dados válidos?}
    LOGIN_VALID -->|Não| LOGIN_ERROR[Exibir mensagem de erro]
    LOGIN_ERROR --> LOGIN
    LOGIN_VALID -->|Sim| AUTH[Firebase Authentication valida credenciais]
    AUTH --> AUTH_OK{Autenticação aprovada?}
    AUTH_OK -->|Não| AUTH_ERROR[Exibir erro do Firebase]
    AUTH_ERROR --> LOGIN
    AUTH_OK -->|Sim| TOKEN_LOGIN[Salvar ou atualizar token FCM]
    TOKEN_LOGIN --> HOME[Exibir tela inicial]

    LOGIN -->|Criar conta| SIGNUP[Informar nome, e-mail e senha]
    SIGNUP --> CREATE_AUTH[Criar usuário no Firebase Auth]
    CREATE_AUTH --> CREATE_OK{Usuário criado?}
    CREATE_OK -->|Não| SIGNUP_ERROR[Exibir erro de cadastro]
    SIGNUP_ERROR --> SIGNUP
    CREATE_OK -->|Sim| CREATE_DOC[Criar users/uid no Firestore]
    CREATE_DOC --> TOKEN_LOGIN

    LOGIN -->|Recuperar senha| RESET[Firebase Auth envia e-mail de recuperação]
    RESET --> LOGIN

    SESSION -->|Sim| TOKEN_SESSION[Atualizar token FCM]
    TOKEN_SESSION --> HOME

    HOME --> ACTION{Qual ação o usuário escolheu?}

    ACTION -->|Ajustes| SETTINGS[Atualizar nome, e-mail ou senha; sair ou excluir conta]
    SETTINGS --> SETTINGS_AUTH[Firebase Auth; nome também mesclado em users/uid]
    SETTINGS_AUTH --> HOME

    ACTION -->|Gravar vídeo/áudio| LOCAL_MEDIA[Salvar no dispositivo; tela atual não envia ao Firebase]
    LOCAL_MEDIA --> HOME

    ACTION -->|Ver evidências| EVIDENCE[Galeria restrita no app; consulta evidencias]
    EVIDENCE --> HOME

    ACTION -->|Cadastrar contato| CONTACT_FORM[Informar nome completo e e-mail Alibis; telefone opcional]
    CONTACT_FORM --> SEARCH_USER[Buscar e-mail em users]
    SEARCH_USER --> FOUND{Conta Alibis encontrada?}
    FOUND -->|Sim, não é a própria conta| LINK_CONTACT[Adicionar UID em trustedContacts]
    FOUND -->|Não ou é a própria conta| CONTACT_ERROR[Exibir erro e não salvar]
    LINK_CONTACT --> SAVE_CONTACT[Salvar trusted_contacts/contato]
    SAVE_CONTACT --> CONTACT_OK{Salvou corretamente?}
    CONTACT_OK -->|Não| CONTACT_ERROR[Exibir erro]
    CONTACT_OK -->|Sim| CONTACT_LIST[Exibir contato cadastrado]
    CONTACT_ERROR --> CONTACT_FORM
    CONTACT_LIST --> HOME

    ACTION -->|Ativar SOS| SOS_WRITE[Gravar is_sos_active = true]
    SOS_WRITE --> SOS_TRIGGER[Cloud Function detecta alteração]
    SOS_TRIGGER --> SOS_CONTACTS{Existem contatos com UID?}
    SOS_CONTACTS -->|Não| SOS_LOG[Registrar no log: sem contatos]
    SOS_CONTACTS -->|Sim| READ_TOKENS[Buscar fcmToken dos contatos]
    READ_TOKENS --> HAS_TOKENS{Existem tokens FCM?}
    HAS_TOKENS -->|Não| TOKEN_LOG[Registrar no log: sem tokens]
    HAS_TOKENS -->|Sim| SEND_SOS[Enviar alerta SOS via FCM]
    SOS_WRITE --> START_GPS[Iniciar rastreamento GPS em paralelo ao trigger]
    START_GPS --> GPS_PERMISSION{GPS e permissão disponíveis?}
    GPS_PERMISSION -->|Não| SOS_ACTIVE_WARNING[Manter SOS ativo e exibir aviso]
    GPS_PERMISSION -->|Sim| GPS_STREAM[Obter posição a cada 10 metros]
    GPS_STREAM --> SAVE_LOCATION[Salvar latitude, longitude e horário em users/uid]
    SAVE_LOCATION --> GPS_STREAM
    SOS_ACTIVE_WARNING --> SOS_SCREEN[Exibir SOS ativo]
    START_GPS --> SOS_SCREEN
    SEND_SOS --> SOS_SCREEN
    SOS_LOG --> SOS_SCREEN
    TOKEN_LOG --> SOS_SCREEN

    ACTION -->|Desativar SOS| STOP_GPS[Parar rastreamento GPS]
    STOP_GPS --> SOS_OFF[Gravar is_sos_active = false]
    SOS_OFF --> HOME

    ACTION -->|Abrir alerta recebido| FCM_CLICK[Usuário toca na notificação SOS]
    FCM_CLICK --> VALIDATE_DATA{userId, latitude e longitude válidos?}
    VALIDATE_DATA -->|Não| NOTIFICATION_ERROR[Ignorar payload inválido]
    VALIDATE_DATA -->|Sim| MAP[ Abrir mapa do usuário em modo SOS]
    MAP --> LOCATION_ACCESS{Usuário é contato autorizado?}
    LOCATION_ACCESS -->|Não| ACCESS_DENIED[Negar visualização]
    LOCATION_ACCESS -->|Sim| READ_LOCATION[Ler localização atual em users/uid]
    READ_LOCATION --> MAP

    HOME --> EXIT{Usuário saiu da conta?}
    EXIT -->|Sim| SIGNOUT[FirebaseAuth.signOut]
    SIGNOUT --> LOGIN
    EXIT -->|Não| ACTION
```

### Leitura resumida do fluxo

1. O aplicativo inicia e verifica se existe uma sessão do Firebase Auth.
2. Sem sessão, o usuário faz login ou cadastro; com sessão, segue para a tela
   inicial.
3. Na tela inicial, contatos são vinculados no Firestore; gravações de câmera
   e áudio permanecem locais; SOS grava o estado e dispara a Cloud Function.
4. A Cloud Function busca tokens FCM dos contatos vinculados e envia o alerta.
5. O GPS salva a posição periodicamente enquanto o SOS estiver ativo.
6. Ao receber o alerta, o contato autorizado abre o mapa na localização enviada.

## 1. Arquitetura geral

```mermaid
flowchart TD
    U[Usuário] --> APP[Aplicativo Flutter]
    APP --> INIT[Inicialização]
    INIT --> AUTH[Firebase Authentication]
    INIT --> FS[Cloud Firestore]
    INIT --> ST[Cloud Storage]
    INIT --> FCM[Firebase Cloud Messaging]
    INIT --> GPS[GPS / Geolocator]
    INIT --> CAM[Câmera e mídia locais quando abertas]

    AUTH --> USER[users/{uid}]
    FS --> USER
    ST --> FILES[Arquivos de perfil e vídeos]
    FCM --> TOKEN[FCM token em users/{uid}]

    USER --> TRIGGER[Cloud Function onSosStatusChange]
    TRIGGER --> CONTACTS[Contatos confiáveis]
    TRIGGER --> FCM
    FCM --> DEVICE[Notificação no dispositivo do contato]

    GPS --> USER
    CAM --> LOCAL[Arquivos locais do dispositivo]

    RULES[firestore.rules] -. autoriza .-> FS
    RULES -. autoriza .-> EVID[evidencias]
    RULES -. autoriza .-> CS[camera_sessions; sem gravação pelo app atual]
```

## 2. Inicialização da aplicação

```mermaid
sequenceDiagram
    participant App as Flutter
    participant Firebase as Firebase Core
    participant Notify as NotificationService
    participant FCM as Firebase Messaging
    participant DB as Firestore

    App->>Firebase: Firebase.initializeApp(DefaultFirebaseOptions)
    Firebase-->>App: Instância Firebase pronta
    App->>App: runApp()
    App->>Notify: initialize() opcional após runApp
    Notify->>FCM: Solicita permissão
    Notify->>FCM: Obtém token
    Notify->>DB: users/{uid}.fcmToken = token
```

A câmera só solicita permissões e enumera dispositivos ao abrir `CameraScreen`;
ela não é inicializada em `main.dart`. A tela grava mídia localmente.

Arquivos principais:

- `lib/main.dart`: inicialização, orientação e rotas.
- `lib/firebase_options.dart`: projeto Firebase `alibis-58755`.
- `lib/services/notification_service.dart`: token, mensagens em primeiro plano
  e abertura por notificação.

## 3. Cadastro, login e recuperação de senha

```mermaid
flowchart TD
    START([Usuário abre o app]) --> SESSION{Sessão Firebase existente?}
    SESSION -->|Sim| HOME[Home]
    SESSION -->|Não| LOGIN[Tela de login]

    LOGIN --> CREDENTIALS[Valida e-mail e senha]
    CREDENTIALS --> SIGNIN[signInWithEmailAndPassword]
    SIGNIN -->|Sucesso| TOKEN[Atualiza token FCM]
    TOKEN --> HOME
    SIGNIN -->|Falha| AUTHERR[Exibe erro de autenticação]

    LOGIN --> RESET[Solicita recuperação]
    RESET --> RESETMAIL[sendPasswordResetEmail]
    RESETMAIL --> RESETOK[Firebase envia e-mail]

    LOGIN --> SIGNUP[Tela de cadastro]
    SIGNUP --> CREATE[createUserWithEmailAndPassword]
    CREATE --> PROFILE[updateDisplayName]
    PROFILE --> USERDOC[Cria users/{uid}]
    USERDOC --> FIELDS[uid, nome, email, localização inicial,\ntrustedContacts e is_sos_active]
    FIELDS --> TOKEN
```

O documento inicial do usuário é criado em
`lib/screens/signup_screen.dart`. A autenticação fica no Firebase Auth; os
dados complementares ficam no Firestore.

## 4. Modelo de dados do Firestore

```mermaid
erDiagram
    USER {
        string uid
        string nome
        string email
        string photoUrl
        string fcmToken
        number latitude
        number longitude
        geopoint last_location
        timestamp last_update
        timestamp lastUpdate
        boolean is_sos_active
        boolean isLocationPublic
        string trackedDeviceId
        array trustedContacts
        timestamp createdAt
    }

    TRUSTED_CONTACT {
        string id
        string name
        string phone
        string email
        string linkedUid
        string app
        timestamp createdAt
    }

    VIDEO {
        string id
        string url
        string name
        timestamp timestamp
    }

    CAMERA_SESSION {
        string sessionId
        string userId
        string status
        timestamp createdAt
    }

    USER ||--o{ TRUSTED_CONTACT : "users/{uid}/trusted_contacts"
    USER ||--o{ VIDEO : "helper StorageService não chamado pelas telas atuais"
```

Coleções e subcoleções observadas:

| Caminho | Uso |
|---|---|
| `users/{uid}` | Perfil, localização atual, estado SOS, token FCM e permissões |
| `users/{uid}/trusted_contacts/{contactId}` | Dados do contato Alibis e UID vinculado |
| `users/{uid}/videos/{videoId}` | Escrito pelo helper `StorageService.uploadVideo`, sem chamadas nas telas atuais |
| `camera_sessions/{sessionId}` | Regra exige autenticação; o app atual não grava sessões |
| `evidencias/{registro}` | Evidências externas, com `device_id` e `sha256` |

## 5. Helper de foto de perfil no Storage (não ligado à interface atual)

```mermaid
sequenceDiagram
    participant Helper as StorageService
    participant Picker as ImagePicker
    participant Storage as Firebase Storage
    participant Auth as Firebase Auth
    participant DB as Firestore

    Helper->>Picker: pickImage(galeria, 512x512, qualidade 75)
    Picker-->>Helper: XFile
    Helper->>Storage: putFile(users/{uid}/profile/profile_{uid}_{timestamp}.jpg)
    Storage-->>Helper: TaskSnapshot
    Helper->>Storage: getDownloadURL()
    Storage-->>Helper: URL da imagem
    Helper->>Auth: updatePhotoURL(URL)
    Helper->>Auth: reload()
    Helper->>DB: merge users/{uid}.photoUrl = URL
    DB-->>Helper: Perfil salvo
```

O método `pickAndUploadProfilePhoto` existe em `StorageService`, mas não há
chamada a ele nas telas atuais. `SettingsScreen` apenas lê e exibe a foto já
presente no Firebase Auth. O helper, se chamado, envia ao Storage, atualiza
Firebase Auth e mescla `photoUrl` em `users/{uid}`.

## 6. Rastreamento de localização

```mermaid
flowchart TD
    START([Home ou SOS inicia rastreamento]) --> SERVICE{GPS habilitado?}
    SERVICE -->|Não| SETTINGS[Abre configurações de localização]
    SERVICE -->|Sim| PERMISSION{Permissão concedida?}
    PERMISSION -->|Não| REQUEST[Solicita permissão]
    REQUEST --> DENIED{Negada?}
    DENIED -->|Sim| ERROR[Retorna erro]
    DENIED -->|Não| STREAM
    PERMISSION -->|Sim| STREAM[Geolocator position stream]
    STREAM --> DIST[Atualiza a cada 10 metros]
    DIST --> WRITE[merge users/{uid}]
    WRITE --> LOCATION[latitude, longitude,\nlast_location, last_update, lastUpdate]
    LOCATION --> STREAM
```

Implementação: `lib/services/location_service.dart`. A tela inicial também
possui lógica própria de localização para atualizar o mapa; isso significa que
há dois consumidores de GPS no aplicativo e eles não são uma única fila
backend.

## 7. Ativação do SOS e notificação

```mermaid
sequenceDiagram
    participant User as Usuário
    participant Emergency as EmergencyScreen
    participant DB as Firestore
    participant Function as Cloud Function
    participant Contacts as users/{contactUid}
    participant FCM as Firebase Cloud Messaging
    participant Device as Dispositivo do contato

    User->>Emergency: Mantém SOS pressionado
    Emergency->>DB: users/{uid}.is_sos_active = true
    DB-->>Emergency: Snapshot atualizado
    DB->>Function: onUpdate(users/{userId})
    Function->>Function: Compara valor anterior e novo
    alt Mudou de false para true
        Function->>DB: Lê lista trustedContacts
        loop Cada UID
            Function->>Contacts: Busca fcmToken
        end
        Contacts-->>Function: Tokens encontrados
        Function->>FCM: sendEachForMulticast
        FCM->>Device: Alerta SOS com userId, latitude e longitude
    else Sem contatos ou tokens
        Function-->>Function: Registra motivo no log
    end
    Emergency->>Emergency: Inicia rastreamento GPS
```

Ao tocar na notificação, `NotificationService` valida `type`, `userId`,
`latitude` e `longitude` e abre `FullMapScreen` no modo SOS. Ao desativar, o
app interrompe o stream de GPS e grava `is_sos_active = false`. O SOS não envia
e-mails automaticamente; o e-mail no contato é usado para encontrar e vincular
uma conta Alibis.

## 8. Cadastro de contatos do Alibis

```mermaid
flowchart TD
    OPEN([Usuário abre contatos]) --> READ[Stream users/{uid}/trusted_contacts]
    READ --> LIST[Exibe contatos]
    LIST --> ADD[Novo contato]
    ADD --> FORM[Nome completo e e-mail obrigatórios; telefone opcional]
    FORM --> QUERY[Busca users por e-mail]
    QUERY --> FOUND{Conta encontrada e não é a própria?}
    FOUND -->|Sim| LINK[Adicionar UID em trustedContacts]
    FOUND -->|Não| ERROR[Exibir erro; não salvar]
    LINK --> SAVE[Salvar vínculo e trusted_contacts em lote]
    SAVE --> SUCCESS[Fecha modal e exibe sucesso]
    LIST --> DELETE[Desliza para excluir]
    DELETE --> PRIVACY[Remove UID de trustedContacts, se vinculado]
    PRIVACY --> DELETE_DOC[Exclui trusted_contacts/{id}]
```

## 9. Autorização para visualizar localização

```mermaid
flowchart TD
    REQUEST[Usuário solicita mapa de outro UID] --> AUTH{Usuário autenticado?}
    AUTH -->|Não| DENY[Não permite]
    AUTH -->|Sim| SAME{UID do alvo é o próprio UID?}
    SAME -->|Sim| ALLOW[Permite]
    SAME -->|Não| TARGET[Lê users/{targetUid}]
    TARGET --> TRUSTED{Meu UID está em trustedContacts do alvo?}
    TRUSTED -->|Sim| ALLOW
    TRUSTED -->|Não| DENY
```

Implementação: `lib/services/privacy_service.dart`. O campo
`isLocationPublic` é gravado, mas não é usado na verificação atual de
`canSeeLocation`.

## 10. Câmera local, evidências e conversão AVI

```mermaid
flowchart LR
    CAMERA[Tela de câmera] --> CAPTURE[Captura imagem/vídeo]
    CAPTURE --> LOCAL[Arquivo local]
    LOCAL --> SAVE[VideoService.saveVideoLocally]
    SAVE --> APPFILES[Armazenamento local e galeria do dispositivo]

    SOURCE[Origem externa] --> EVIDENCE[Firestore evidencias/{registro}]
    EVIDENCE --> GALLERY[Galeria: leitura e rename display_name]
    EVIDENCE --> AVI{URL AVI?}
    AVI -->|Sim| FUNCTION[Cloud Function + FFmpeg]
    FUNCTION --> STORAGE[Cloud Storage evidencias/{id}.mp4]
    STORAGE --> SIGNED[URL assinada e conversion_status no Firestore]
    AVI -->|Não| PLAYER[Player usa URL de origem]
```

Os vídeos capturados pela câmera e o áudio são salvos localmente; as telas atuais
não os enviam ao Firebase. `StorageService.uploadVideo` existe, mas não é
chamado pela interface. A galeria consulta evidências externas. Arquivos AVI
podem ser convertidos na Cloud Function ou, como fallback, localmente no
dispositivo.

## 11. Regras e autorização atualmente publicadas

```mermaid
flowchart TD
    REQUEST[Requisição ao Firestore] --> AUTH{request.auth != null?}
    AUTH -->|Não| BLOCK[Bloqueada]
    AUTH -->|Sim| PATH{Caminho}
    PATH --> USERS[users/{userId} e subcoleções]
    USERS --> USERALLOW[Leitura e escrita permitidas]
    PATH --> CAMERA[camera_sessions]
    CAMERA --> CAMALLOW[Leitura e escrita permitidas]
    PATH --> EVID[evidencias]
    EVID --> CREATE{Criação com device_id e sha256?}
    CREATE -->|Sim| CREATEALLOW[Criar permitido]
    CREATE -->|Não| BLOCK
    EVID --> READ[Leitura condicional pelo e-mail admin]
    EVID --> UPDATE[Update admin só display_name]
    EVID --> DELETE[Delete bloqueado]
```

As regras estão em `firestore.rules`. Elas exigem apenas autenticação para
quase todo o conteúdo de `users`, sem verificar se o usuário autenticado é o
proprietário do `{userId}`. Para `evidencias`, a regra contém uma permissão de
leitura condicional pelo e-mail admin e também uma regra `allow read: if false`;
como permissões `allow` correspondentes são combinadas por OR, a condição do
admin continua permitindo leitura. O Storage não aparece no `firebase.json` nem
há um arquivo de regras de Storage no repositório, portanto o bucket e suas
regras devem ser conferidos no Firebase Console.

## 12. Pontos de atenção identificados

1. **Regras do Firestore são amplas.** Qualquer usuário autenticado pode ler ou
   escrever documentos de outros usuários em `users/{userId}` e nas
   subcoleções. Em produção, a autorização deve validar `request.auth.uid`.
2. **Storage precisa ser provisionado e ter regras próprias.** Um erro 404 no
   upload indica bucket inexistente, incorreto ou não habilitado; isso não é
   corrigido no Firestore.
3. **App Check não está instalado no cliente.** O aviso
   `No AppCheckProvider installed` não explica o 404, mas reduz a proteção
   contra requisições não verificadas.
4. **O token FCM fica em um único campo.** Se o usuário usar vários
   dispositivos, o último token substitui os anteriores.
5. **A Function só dispara na transição `false -> true`.** Regravar `true`
   enquanto o SOS já está ativo não envia uma nova notificação.
6. **Mídia capturada fica local.** As telas de câmera/áudio não chamam os
   helpers existentes de upload ao Firebase Storage.

## 13. Mapa de arquivos backend/client-service

| Arquivo | Responsabilidade |
|---|---|
| `lib/main.dart` | Inicialização Firebase, notificações opcionais e rotas |
| `lib/firebase_options.dart` | Configuração do projeto Firebase |
| `lib/services/location_service.dart` | GPS, localização no Firestore e estado SOS |
| `lib/services/storage_service.dart` | Helpers de upload para Storage (sem chamadas nas telas atuais) |
| `lib/services/privacy_service.dart` | Contatos confiáveis e autorização de localização |
| `lib/services/notification_service.dart` | FCM, token e navegação ao abrir alerta |
| `lib/screens/login_screen.dart` | Login e recuperação de senha |
| `lib/screens/signup_screen.dart` | Cadastro e criação do documento do usuário |
| `lib/screens/emergency_screen.dart` | Ativação SOS, GPS, ligações e gravação |
| `lib/screens/trusted_contacts_screen.dart` | CRUD visual de contatos |
| `lib/screens/full_map_screen.dart` | Exibição da localização e acompanhamento |
| `lib/screens/camera_screen.dart` | Captura e salvamento local de vídeos |
| `functions/index.js` | Trigger backend para notificação SOS |
| `firestore.rules` | Regras de segurança do Firestore |
