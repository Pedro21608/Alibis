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

```text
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
