<div align="center">

[![English](https://img.shields.io/badge/lang-English-blue.svg)](README.md)
[![Português](https://img.shields.io/badge/lang-Português-green.svg)](README.pt-BR.md)

</div>

# 🛡️ ÁLIBIS — Ecossistema de Segurança Pessoal e Evidências Digitais

> *Conectando histórias. Revelando verdades.*

O **ÁLIBIS** é um sistema completo de **IoT (Internet das Coisas)** voltado à segurança pessoal urbana e à coleta íntegra de evidências em situações de risco. Desenvolvido como Trabalho de Conclusão de Curso (TCC) no Técnico em Desenvolvimento de Sistemas da **ETEC Lauro Gomes (2026)**, o projeto integra hardware embarcado vestível, aplicativo mobile multiplataforma e portal web de monitoramento em tempo real.

---

## 🎯 O Problema e a Solução

Dados levantados durante a pesquisa do projeto apontam que cerca de **62% dos inquéritos de homicídio em São Paulo são arquivados**, em grande parte por ausência ou fragilidade de provas materiais, enquanto **97% das mulheres** relatam já ter sofrido algum tipo de assédio no transporte público.

O **ÁLIBIS** atua diretamente nessa lacuna probatória unindo discrição, acionamento rápido e cadeia de custódia digital:
* **Acionamento de Emergência:** Botão físico de pânico no dispositivo e acionamento SOS no aplicativo.
* **Registro Audiovisual com Integridade:** Captura de vídeo em container AVI (MJPEG) com índice `idx1` e cálculo automático de hash **SHA-256** no próprio hardware antes do envio à nuvem.
* **Geolocalização e Tempo Real:** Coordenadas GPS, altitude, precisão (HDOP) e carimbo de tempo atômico **UTC** sincronizados via satélite.
* **Rede de Apoio:** Alertas instantâneos (FCM) e compartilhamento de localização ao vivo com contatos de confiança.

---

## 🏗️ Arquitetura do Sistema

O projeto é dividido em três frentes principais que se comunicam através de serviços em nuvem (**Firebase** e **Supabase**):

    ┌──────────────────────────────┐
    │      HARDWARE EMBARCADO      │
    │  LILYGO T-Beam (Mestre/GPS)  │
    │  ESP32-CAM + OV3660 (Vídeo)  │
    └──────────────┬───────────────┘
                   │ UART (115200 bps) + Wi-Fi (TLS)
           ┌───────┴───────┐
           ▼               ▼
    ┌─────────────┐ ┌──────────────┐
    │  SUPABASE   │ │   FIREBASE   │
    │  Storage    │ │ Auth, FCM &  │
    │ (Vídeos AVI)│ │  Firestore   │
    └──────┬──────┘ └──────┬───────┘
           │               │
           └───────┬───────┘
                   ▼
    ┌──────────────────────────────┐
    │      APLICAÇÕES CLIENTE      │
    │ • App Mobile (Flutter/Dart)  │
    │ • Portal Web (React/Vite)    │
    └──────────────────────────────┘

### 1. Hardware Embarcado (`/firmware`)
Arquitetura distribuída entre dois microcontroladores comunicando-se via serial (UART) com gerenciamento inteligente de energia (os rádios Wi-Fi nunca operam simultaneamente para evitar picos de corrente):
* **Módulo Mestre (`LILYGO T-Beam 433MHz`):** Gerencia o botão de acionamento (`GPIO 38`), display OLED (`SSD1306`), módulo GPS (`TinyGPS++` com leitura de satélites em vista `GPGSV`/`GNGSV` e hora UTC), gerenciamento de bateria 18650 via PMU `AXP192`, autenticação anônima no Firebase, gravação de metadados no Firestore e **fila de resiliência offline em memória NVS (`Preferences`)** para reenvio automático caso a rede caia.
* **Módulo de Captura (`ESP32-CAM AI-Thinker` + sensor `OV3660`):** Opera em *standby* frio (câmera em *power-down*) e grava vídeos VGA/QVGA a 12 FPS no cartão microSD (`SD_MMC` 1-bit) em formato RIFF/AVI válido. Ao encerrar, calcula o hash **SHA-256** (`mbedtls`), realiza o upload para o **Supabase Storage** e retorna o payload JSON para a T-Beam.

### 2. Aplicativo Mobile (`/app`)
Desenvolvido em **Flutter (Dart)** com Material 3:
* Autenticação completa (E-mail/Senha e Google) via **Firebase Authentication**.
* Mapa interativo em tempo real (`flutter_map` + OpenStreetMap) exibindo a posição e o nível de bateria do dispositivo.
* Tela de **Emergência (SOS)** com acionamento por pressão contínua, atalhos diretos para Polícia Militar (190) e SAMU (192), além de **Chamada Falsa** e gravação silenciosa.
* Gerenciamento de **Contatos de Confiança** e notificações *push* via **Firebase Cloud Messaging (FCM)** + **Cloud Functions** (incluindo conversão automática de `.avi` para `.mp4`).
* Galeria de evidências com reprodutor de vídeo integrado e personalização de temas (Claro, Escuro, Alto Contraste e cores de destaque).

### 3. Portal Web & Desktop (`/web`) https://alibis-58755.web.app/
Desenvolvido em **React**, **Vite** e **Tailwind CSS** (com suporte opcional a empacotamento desktop via **Electron**):
* Landing page institucional apresentando o produto, hardware e especificações técnicas.
* Dashboard autenticado com **Mapa ao Vivo (`Leaflet` + OpenStreetMap)** atualizado em tempo real via `onSnapshot` do Cloud Firestore.
* Manutenção completa de perfil, validação de força de senha, **Modo Fácil**, leitura em voz alta e link direto para download do APK via GitHub Releases.

---

## 🛠️ Stack Tecnológica

| Camada | Tecnologias |
| :--- | :--- |
| **Hardware & Firmware** | C++ (Arduino Framework), ESP32, LILYGO T-Beam, ESP32-CAM (OV3660), TinyGPS++, ArduinoJson, mbedTLS |
| **Mobile** | Flutter v3.26, Dart v3.12, Geolocator, Flutter Map, Firebase SDK |
| **Web & Desktop** | React, Vite, Tailwind CSS, Leaflet, OpenStreetMap, Electron |
| **Backend & Cloud** | Firebase (Authentication, Cloud Firestore, Cloud Functions, FCM, Hosting), Supabase (Storage) |
| **Design & Modelagem** | Figma, Blender (modelagem 3D do case), Microsoft Visio |

---

## 📂 Estrutura Sugerida do Repositório

    alibis/
    ├── firmware/
    │   ├── tbeam_master/        # Código-fonte do módulo mestre (LILYGO T-Beam)
    │   └── esp32cam_capture/    # Código-fonte do módulo de câmera (ESP32-CAM)
    ├── app/                     # Aplicativo multiplataforma (Flutter + Cloud Functions)
    ├── web/                     # Portal web de apresentação e rastreamento (React + Vite)
    ├── docs/                    # Diagramas UML, DER, fluxogramas e dicionários de dados
    └── README.md

---

## 🚀 Como Executar Localmente

### Pré-requisitos
* **Web:** Node.js (v18+) e npm
* **Mobile:** Flutter SDK (v3.26+) e Dart (v3.12+)
* **Hardware:** Arduino IDE (v2.3+) ou PlatformIO com suporte às placas ESP32

### 1. Portal Web
    cd web
    npm install
    npm run dev

### 2. Aplicativo Mobile
    cd app
    flutter pub get
    flutter run

### 3. Firmware (T-Beam e ESP32-CAM)
1. Crie um arquivo `secrets.h` dentro das pastas de cada placa contendo suas credenciais (`WIFI_SSID`, `WIFI_PASS`, `FIREBASE_API_KEY`, `FIREBASE_PROJECT_ID`, `SUPABASE_URL`, `SUPABASE_KEY`, `SUPABASE_BUCKET` e `DEVICE_ID`).
2. Compile e grave o firmware da **ESP32-CAM** (placa *AI Thinker ESP32-CAM*) e da **LILYGO T-Beam** (placa *TTGO T-Beam*).
3. Conecte a UART cruzada entre as placas (`T-Beam TX 14 -> CAM RX 13` e `T-Beam RX 13 <- CAM TX 12`) compartilhando o mesmo GND.

---

## ⚠️ Limitações Conhecidas e Trabalhos Futuros

Como protótipo funcional de validação arquitetural, a versão atual possui pontos mapeados para evolução:
* **Áudio e Conectividade:** Inclusão de microfone I2S na placa de captura e ativação do transceptor **LoRa 433 MHz** (já presente na T-Beam) para envio de alertas sem dependência de Wi-Fi.
* **Segurança Avançada:** Migração de URLs públicas no Storage para URLs assinadas temporárias, validação de certificado Root CA no cliente TLS do ESP32 e assinatura digital assimétrica junto ao hash SHA-256.
* **Miniaturização:** Integração dos módulos em uma PCB única customizada para o formato final de colar vestível e integração com fechaduras eletrônicas residenciais.

---

## 👥 Equipe de Desenvolvimento

Projeto desenvolvido pelos alunos do 3º ano do Ensino Médio Integrado ao Técnico em Desenvolvimento de Sistemas — **ETEC Lauro Gomes (2026)**:

* **Artur Borges de Carvalho** — Desenvolvimento Mobile e Banco de Dados
* **Danilo Henrique Bonini** — Coordenação de Projeto, Negócios e Viabilidade
* **Douglas Santos Exel** — Administração e Soluções
* **Guilherme Freitas de Oliveira** — Documentação, Testes e Modelagem 3D
* **João Luiz Lima Vilar** — Desenvolvimento Web e Modelagem 3D
* **Maryelle Araújo de Goes** — Documentação e Gestão
* **Pedro Henrique Vidal Silva** — Administração e Acessibilidade
* **Pedro Sales Lima** — Líder de Prototipagem e Desenvolvimento de Hardware

**Orientação:** Profª. Rosa Mitiko Shimizu

---

## 📄 Licença

Este projeto está licenciado sob os termos da licença **Apache 2.0** — consulte o arquivo [LICENSE](LICENSE) para mais detalhes.
