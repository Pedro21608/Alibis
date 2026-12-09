<div align="center">

[![English](https://img.shields.io/badge/lang-English-blue.svg)](README.md)
[![Português](https://img.shields.io/badge/lang-Português-green.svg)](README.pt-BR.md)

</div>

# 🛡️ ALIBIS — Personal Safety & Digital Evidence Ecosystem

> *Connecting stories. Revealing truths.*

**ALIBIS** is an end-to-end **IoT (Internet of Things)** system designed for urban personal safety and tamper-evident digital forensics in high-risk situations. Developed as a Capstone Project (*Trabalho de Conclusão de Curso*) for the Systems Development Technical Program at **ETEC Lauro Gomes (2026)**, the ecosystem integrates wearable embedded hardware, a cross-platform mobile application, and a real-time web monitoring portal.

---

## 🎯 Problem & Solution

Research conducted during the project's inception revealed that roughly **62% of homicide investigations in São Paulo are shelved**, largely due to the lack or fragility of material evidence, while **97% of women** report having experienced harassment on public transit.

**ALIBIS** directly addresses this evidentiary gap by combining discretion, rapid triggering, and a digital chain of custody:

* **Emergency Triggering:** Dedicated physical panic button on the wearable device alongside an SOS trigger in the mobile app.
* **Tamper-Evident Audiovisual Recording:** Video capture in a valid AVI container (MJPEG with `idx1` index) paired with on-device **SHA-256** cryptographic hashing prior to cloud upload.
* **Geolocation & Atomic Time:** GPS coordinates, altitude, dilution of precision (HDOP), and satellite-synchronized **UTC** timestamps.
* **Support Network:** Instant push alerts (FCM) and live location sharing with trusted emergency contacts.

---

## 🏗️ System Architecture

The ecosystem is divided into three main layers communicating through cloud infrastructure (**Firebase** and **Supabase**):

```text
┌──────────────────────────────┐
│      EMBEDDED HARDWARE       │
│  LILYGO T-Beam (Master/GPS)  │
│  ESP32-CAM + OV3660 (Video)  │
└──────────────┬───────────────┘
               │ UART (115200 bps) + Wi-Fi (TLS)
       ┌───────┴───────┐
       ▼               ▼
┌─────────────┐ ┌──────────────┐
│  SUPABASE   │ │   FIREBASE   │
│  Storage    │ │ Auth, FCM &  │
│ (AVI Video) │ │  Firestore   │
└──────┬──────┘ └──────┬───────┘
       │               │
       └───────┬───────┘
               ▼
┌──────────────────────────────┐
│     CLIENT APPLICATIONS      │
│ • Mobile App (Flutter/Dart)  │
│ • Web Portal (React/Vite)    │
└──────────────────────────────┘
```

### 1. Embedded Hardware (`/firmware`)

A dual-microcontroller architecture communicating over UART with smart power management (Wi-Fi radios never operate simultaneously to prevent current spikes):

* **Master Module (`LILYGO T-Beam 433MHz`):** Handles the emergency button (`GPIO 38`), OLED display (`SSD1306`), GPS receiver (`TinyGPS++` parsing `GPGSV`/`GNGSV` satellites-in-view and UTC time), 18650 Li-Ion battery telemetry via the `AXP192` PMU, anonymous Firebase authentication, Firestore metadata logging, and an **offline resilience queue stored in NVS (`Preferences`)** for automatic retry upon network recovery.
* **Capture Module (`ESP32-CAM AI-Thinker` + `OV3660` sensor):** Operates in cold standby (camera sensor powered down) and records VGA/QVGA video at 12 FPS onto a microSD card (`SD_MMC` 1-bit) using a valid RIFF/AVI container. Upon completion, it computes the **SHA-256** hash (`mbedtls`), uploads the file to **Supabase Storage**, and returns the JSON payload over serial to the T-Beam.

### 2. Mobile Application (`/app`)

Built with **Flutter (Dart)** following Material 3 guidelines:

* Full authentication (Email/Password and Google Sign-In) powered by **Firebase Authentication**.
* Interactive real-time map (`flutter_map` + OpenStreetMap) displaying device coordinates and live battery percentage.
* **Emergency (SOS)** screen featuring hold-to-trigger activation, quick-dial shortcuts to Police (190) and Ambulance/SAMU (192), plus a **Fake Call** simulator and discreet local recording.
* **Trusted Contacts** management and instant push notifications via **Firebase Cloud Messaging (FCM)** + **Cloud Functions** (including automated `.avi` to `.mp4` transcoding).
* Evidence gallery with an integrated video player and accessibility-first theming (Light, Dark, High Contrast, and custom accent colors).

### 3. Web & Desktop Portal (`/web`) https://alibis-58755.web.app/

Built with **React**, **Vite**, and **Tailwind CSS** (with optional desktop packaging via **Electron**):

* Institutional landing page showcasing the product concept, wearable form factor, and hardware architecture.
* Authenticated dashboard featuring a **Live Tracking Map (`Leaflet` + OpenStreetMap)** synchronized in real time via Cloud Firestore `onSnapshot` listeners.
* Complete user profile management, password strength validation, **Easy Mode**, text-to-speech screen reading, and direct APK download integration via GitHub Releases.

---

## 🛠️ Tech Stack

| Layer | Technologies |
| :--- | :--- |
| **Hardware & Firmware** | C++ (Arduino Framework), ESP32, LILYGO T-Beam, ESP32-CAM (OV3660), TinyGPS++, ArduinoJson, mbedTLS |
| **Mobile** | Flutter v3.26, Dart v3.12, Geolocator, Flutter Map, Firebase SDK |
| **Web & Desktop** | React, Vite, Tailwind CSS, Leaflet, OpenStreetMap, Electron |
| **Backend & Cloud** | Firebase (Authentication, Cloud Firestore, Cloud Functions, FCM, Hosting), Supabase (Storage) |
| **Design & 3D Modeling** | Figma, Blender (wearable enclosure CAD), Microsoft Visio |

---

## 📂 Repository Structure

```text
alibis/
├── firmware/
│   ├── tbeam_master/        # Master controller firmware (LILYGO T-Beam)
│   └── esp32cam_capture/    # Video capture module firmware (ESP32-CAM)
├── app/                     # Cross-platform mobile app (Flutter + Cloud Functions)
├── web/                     # Landing page & live tracking portal (React + Vite)
├── docs/                    # UML diagrams, ERD, flowcharts, and data dictionaries
├── README.md                # Documentation (English)
└── README.pt-BR.md          # Documentation (Portuguese)
```

---

## 🚀 Getting Started

### Prerequisites

* **Web:** Node.js (v18+) and npm
* **Mobile:** Flutter SDK (v3.26+) and Dart (v3.12+)
* **Hardware:** Arduino IDE (v2.3+) or PlatformIO with ESP32 board support

### 1. Web Portal

```bash
cd web
npm install
npm run dev
```

### 2. Mobile App

```bash
cd app
flutter pub get
flutter run
```

### 3. Firmware (T-Beam & ESP32-CAM)

1. Create a `secrets.h` file inside each board's directory containing your environment credentials (`WIFI_SSID`, `WIFI_PASS`, `FIREBASE_API_KEY`, `FIREBASE_PROJECT_ID`, `SUPABASE_URL`, `SUPABASE_KEY`, `SUPABASE_BUCKET`, and `DEVICE_ID`).
2. Compile and flash the firmware onto the **ESP32-CAM** (*AI Thinker ESP32-CAM*) and the **LILYGO T-Beam** (*TTGO T-Beam*).
3. Wire the cross-connected UART lines between both boards (`T-Beam TX 14 -> CAM RX 13` and `T-Beam RX 13 <- CAM TX 12`) sharing a common `GND`.

---

## ⚠️ Known Limitations & Future Roadmap

As a functional architectural prototype, the current release has key milestones mapped for future iterations:

* **Audio & Off-Grid Connectivity:** Integration of an I2S MEMS microphone on the capture board and activation of the onboard **433 MHz LoRa** transceiver (already present on the T-Beam) for zero-Wi-Fi emergency beacons.
* **Hardened Security:** Transitioning from public storage URLs to short-lived signed URLs, enforcing Root CA certificate pinning on the ESP32 TLS client, and pairing asymmetric digital signatures with the SHA-256 hash.
* **Miniaturization:** Consolidating both microcontrollers onto a single custom PCB tailored for the final wearable necklace form factor, alongside smart-lock home integration.

---

## 👥 Development Team

Developed by senior students of the Integrated High School & Systems Development Technical Program — **ETEC Lauro Gomes (2026)**:

* **Artur Borges de Carvalho** — Mobile Development & Database Architecture
* **Danilo Henrique Bonini** — Project Coordination, Business & Viability
* **Douglas Santos Exel** — Administration & Solutions
* **Guilherme Freitas de Oliveira** — Documentation, QA Testing & 3D Modeling
* **João Luiz Lima Vilar** — Web Development & 3D Modeling
* **Maryelle Araújo de Goes** — Documentation & Project Management
* **Pedro Henrique Vidal Silva** — Administration & Accessibility
* **Pedro Sales Lima** — Hardware Prototyping & Embedded Systems Lead

**Faculty Advisor:** Prof. Rosa Mitiko Shimizu

---

## 📄 License

This project is licensed under the **Apache License 2.0** — see the [LICENSE](LICENSE) file for details.
