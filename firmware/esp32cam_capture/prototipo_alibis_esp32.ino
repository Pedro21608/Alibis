// =========================================================================
// ALIBIS - MODULO DE CAPTURA (ESP32-CAM AI-THINKER)
// -------------------------------------------------------------------------
// RESPONSABILIDADES (e SO estas):
//   - gravar video MJPEG em container AVI valido no cartao SD
//   - calcular o hash SHA-256 do arquivo (rádio DESLIGADO)
//   - subir o binario para o Supabase Storage
//   - devolver o resultado para a T-Beam e voltar a dormir
//
// O QUE FOI REMOVIDO DESTA PLACA (foi para a T-Beam):
//   - recepcao/parse da telemetria GPS
//   - conexao com o Firestore (segundo handshake TLS)
//   - qualquer responsabilidade de metadados
//
// PROTOCOLO SERIAL (linhas terminadas em \n, 115200 8N1)
//   T-Beam -> CAM :  TS:AAAAMMDDTHHMMSSZ   (sincroniza nome do arquivo)
//                    START
//                    STOP
//                    PING
//   CAM -> T-Beam :  LOG:<texto>
//                    ACK_START / ACK_STOP / ACK_UPLOAD_DONE
//                    ERR:<texto>
//                    RESULT:{json}
//                    PONG
//
// PINAGEM: em SD_MMC 1-bit (modo usado aqui) o cartao ocupa GPIO 15/14/2,
// deixando 12 e 13 livres para a UART. CUIDADO: GPIO12 e strapping pin
// (MTDI) e precisa estar em NIVEL BAIXO no boot. Se a placa nao bootar,
// coloque um resistor de 10k de GPIO12 para GND.
// =========================================================================

#include <Arduino.h>
#include "esp_camera.h"
#include "FS.h"
#include "SD_MMC.h"
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include "mbedtls/md.h"
#include "secrets.h"

// -------------------------------------------------------------------------
// Detector de brownout: MANTIDO LIGADO de proposito.
// Desligar o brownout nao cria energia - so faz a placa continuar rodando
// com tensao insuficiente, o que corrompe escrita no SD (e evidencia
// corrompida nao serve para nada). Se a sua fonte ainda nao aguentar,
// resolva no hardware: 5V dedicado >= 2A e um capacitor eletrolitico de
// 1000uF entre 5V e GND o mais perto possivel da placa.
// Se precisar MESMO desativar para testes de bancada, troque para 1.
// -------------------------------------------------------------------------
#define DESATIVAR_BROWNOUT 0
#if DESATIVAR_BROWNOUT
  #include "soc/soc.h"
  #include "soc/rtc_cntl_reg.h"
#endif

// ================= PINOS - ESP32-CAM (AI-THINKER) ========================
#define PWDN_GPIO_NUM     32
#define RESET_GPIO_NUM    -1
#define XCLK_GPIO_NUM      0
#define SIOD_GPIO_NUM     26
#define SIOC_GPIO_NUM     27
#define Y9_GPIO_NUM       35
#define Y8_GPIO_NUM       34
#define Y7_GPIO_NUM       39
#define Y6_GPIO_NUM       36
#define Y5_GPIO_NUM       21
#define Y4_GPIO_NUM       19
#define Y3_GPIO_NUM       18
#define Y2_GPIO_NUM        5
#define VSYNC_GPIO_NUM    25
#define HREF_GPIO_NUM     23
#define PCLK_GPIO_NUM     22

#define CAM_RX_PIN        13   // <- TX 14 da T-Beam
#define CAM_TX_PIN        12   // -> RX 13 da T-Beam

HardwareSerial TBeam(1);

// ================= PARAMETROS DE OPERACAO ================================
static const uint8_t  FPS_ALVO           = 12;                    // menos calor e menos bytes que 30fps
static const uint32_t MAX_DURACAO_MS     = 5UL * 60UL * 1000UL;   // corte automatico: 5 min
// Qualidade JPEG (menor numero = melhor imagem e arquivo MAIOR). O upload pelo
// hotspot e o gargalo real (~20 KB/s medido), entao o tamanho do arquivo manda
// no tempo de envio. 14 = ~18 KB/frame; 18 = ~11 KB/frame (cerca de 40% menor).
static const uint8_t  QUALIDADE_JPEG_VGA = 18;
static const uint64_t MAX_BYTES_ARQUIVO  = 32ULL * 1024 * 1024;   // corte automatico: 32 MB
static const uint64_t RESERVA_SD_BYTES   = 8ULL  * 1024 * 1024;   // nao grava se sobrar menos que isso
static const uint8_t  TENTATIVAS_UPLOAD  = 3;

// ================= ESTADO ================================================
bool     gravando        = false;
String   carimboTempo    = "";          // vindo da T-Beam (hora do GPS)
String   nomeArquivo     = "";
String   caminhoArquivo  = "";
uint32_t inicioGravacao  = 0;
uint32_t proximoFrame    = 0;
uint8_t  falhasSDSeguidas = 0;
static const uint8_t MAX_FALHAS_SD_SEGUIDAS = 8;   // ~0.7s de falhas seguidas a 12fps

// ================= LOG ===================================================
void logTB(const String &msg) {
  Serial.println("[CAM] " + msg);
  TBeam.println("LOG:" + msg);
}
void erroTB(const String &msg) {
  Serial.println("[CAM][ERRO] " + msg);
  TBeam.println("ERR:" + msg);
}

// =========================================================================
// ESCRITOR DE AVI (MJPEG) - container RIFF valido, com indice idx1
// -------------------------------------------------------------------------
// O codigo antigo apenas concatenava JPEGs num arquivo chamado ".avi".
// Nenhum player abre aquilo. Aqui escrevemos cabecalho RIFF/hdrl/movi,
// cada frame como chunk "00dc" alinhado em 2 bytes, e no final o indice
// idx1 - que e o que permite dar seek/scrub no video (essencial em pericia).
// =========================================================================
#define AVI_HDR_SIZE 224
static uint8_t  aviHdr[AVI_HDR_SIZE];
static File     fAvi, fIdx;
static uint32_t aviFrames, aviMoviBytes, aviMaiorFrame;
static uint16_t aviLargura, aviAltura;
static const char *IDX_TMP = "/idx.tmp";

static void put32(uint8_t *b, uint32_t off, uint32_t v) {
  b[off] = v & 0xFF; b[off+1] = (v>>8)&0xFF; b[off+2] = (v>>16)&0xFF; b[off+3] = (v>>24)&0xFF;
}
static void put16(uint8_t *b, uint32_t off, uint16_t v) {
  b[off] = v & 0xFF; b[off+1] = (v>>8)&0xFF;
}
static void putFCC(uint8_t *b, uint32_t off, const char *f) {
  memcpy(b + off, f, 4);
}

static bool aviIniciar(const String &caminho, uint16_t w, uint16_t h) {
  aviFrames = 0; aviMoviBytes = 0; aviMaiorFrame = 0;
  aviLargura = w; aviAltura = h;

  fAvi = SD_MMC.open(caminho.c_str(), "w+");
  if (!fAvi) return false;
  SD_MMC.remove(IDX_TMP);
  fIdx = SD_MMC.open(IDX_TMP, "w+");
  if (!fIdx) { fAvi.close(); return false; }

  memset(aviHdr, 0, AVI_HDR_SIZE);
  putFCC(aviHdr,   0, "RIFF"); put32(aviHdr,   4, 0);            // tamanho: corrigido no final
  putFCC(aviHdr,   8, "AVI ");
  putFCC(aviHdr,  12, "LIST"); put32(aviHdr,  16, 192);
  putFCC(aviHdr,  20, "hdrl");
  putFCC(aviHdr,  24, "avih"); put32(aviHdr,  28, 56);
  put32(aviHdr,  32, 1000000UL / FPS_ALVO);   // dwMicroSecPerFrame
  put32(aviHdr,  36, 0);                      // dwMaxBytesPerSec
  put32(aviHdr,  40, 0);                      // dwPaddingGranularity
  put32(aviHdr,  44, 0x10);                   // dwFlags = AVIF_HASINDEX
  put32(aviHdr,  48, 0);                      // dwTotalFrames
  put32(aviHdr,  52, 0);                      // dwInitialFrames
  put32(aviHdr,  56, 1);                      // dwStreams
  put32(aviHdr,  60, 0);                      // dwSuggestedBufferSize
  put32(aviHdr,  64, w);
  put32(aviHdr,  68, h);
  putFCC(aviHdr,  88, "LIST"); put32(aviHdr,  92, 116);
  putFCC(aviHdr,  96, "strl");
  putFCC(aviHdr, 100, "strh"); put32(aviHdr, 104, 56);
  putFCC(aviHdr, 108, "vids");
  putFCC(aviHdr, 112, "MJPG");
  put32(aviHdr, 128, 1);                      // dwScale
  put32(aviHdr, 132, FPS_ALVO);               // dwRate
  put32(aviHdr, 140, 0);                      // dwLength
  put32(aviHdr, 148, 0xFFFFFFFF);             // dwQuality
  put32(aviHdr, 152, 0);                      // dwSampleSize
  put16(aviHdr, 156, 0); put16(aviHdr, 158, 0);   // rcFrame.left/top
  put16(aviHdr, 160, w); put16(aviHdr, 162, h);   // rcFrame.right/bottom (156..163)
  putFCC(aviHdr, 164, "strf"); put32(aviHdr, 168, 40);
  put32(aviHdr, 172, 40);                     // biSize
  put32(aviHdr, 176, w);
  put32(aviHdr, 180, h);
  put16(aviHdr, 184, 1);                      // biPlanes
  put16(aviHdr, 186, 24);                     // biBitCount
  putFCC(aviHdr, 188, "MJPG");                // biCompression
  put32(aviHdr, 192, (uint32_t)w * h * 3);    // biSizeImage
  putFCC(aviHdr, 212, "LIST"); put32(aviHdr, 216, 4);
  putFCC(aviHdr, 220, "movi");

  if (fAvi.write(aviHdr, AVI_HDR_SIZE) != AVI_HDR_SIZE) { fAvi.close(); fIdx.close(); return false; }
  return true;
}

static bool aviAdicionarFrame(const uint8_t *buf, uint32_t len) {
  uint8_t ck[8];
  putFCC(ck, 0, "00dc");
  put32(ck, 4, len);
  if (fAvi.write(ck, 8) != 8) return false;
  if (fAvi.write(buf, len) != len) return false;
  if (len & 1) { uint8_t z = 0; fAvi.write(&z, 1); }             // alinhamento de 2 bytes

  uint8_t e[16];
  putFCC(e, 0, "00dc");
  put32(e, 4, 0x10);                     // AVIIF_KEYFRAME (todo frame MJPEG e keyframe)
  put32(e, 8, aviMoviBytes + 4);         // offset relativo ao FOURCC "movi"
  put32(e, 12, len);
  fIdx.write(e, 16);

  aviMoviBytes += 8 + len + (len & 1);
  if (len > aviMaiorFrame) aviMaiorFrame = len;
  aviFrames++;
  return true;
}

static uint32_t aviFinalizar(uint32_t duracaoMs) {
  // 1) anexa o indice idx1 lendo o arquivo temporario
  uint8_t ck[8];
  putFCC(ck, 0, "idx1");
  put32(ck, 4, aviFrames * 16);
  fAvi.write(ck, 8);

  fIdx.flush();
  fIdx.seek(0);
  uint8_t buf[512];
  while (fIdx.available()) {
    size_t n = fIdx.read(buf, sizeof(buf));
    if (n == 0) break;
    fAvi.write(buf, n);
  }
  fIdx.close();
  SD_MMC.remove(IDX_TMP);

  // 2) corrige o cabecalho agora que sabemos os numeros reais
  uint32_t fps = (duracaoMs > 0) ? (uint32_t)((uint64_t)aviFrames * 1000ULL / duracaoMs) : FPS_ALVO;
  if (fps == 0) fps = 1;
  uint32_t total = AVI_HDR_SIZE + aviMoviBytes + 8 + aviFrames * 16;

  put32(aviHdr,   4, total - 8);                       // RIFF size
  put32(aviHdr,  32, 1000000UL / fps);                 // us por frame REAIS
  put32(aviHdr,  36, (duracaoMs > 0) ? (uint32_t)((uint64_t)aviMoviBytes * 1000ULL / duracaoMs) : 0);
  put32(aviHdr,  48, aviFrames);
  put32(aviHdr,  60, aviMaiorFrame + 8);
  put32(aviHdr, 132, fps);                             // dwRate
  put32(aviHdr, 140, aviFrames);                       // dwLength
  put32(aviHdr, 144, aviMaiorFrame + 8);
  put32(aviHdr, 192, aviMaiorFrame);                   // biSizeImage
  put32(aviHdr, 216, 4 + aviMoviBytes);                // tamanho da LIST movi

  fAvi.seek(0);
  fAvi.write(aviHdr, AVI_HDR_SIZE);
  fAvi.flush();
  fAvi.close();
  return fps;
}

// =========================================================================
// SHA-256 DO ARQUIVO - integridade / cadeia de custodia
// -------------------------------------------------------------------------
// Rodado com o Wi-Fi AINDA DESLIGADO: e trabalho de CPU + leitura de SD,
// barato, e nao concorre com o pico de corrente do radio.
// =========================================================================
// Tenta remontar o SD_MMC quando uma abertura de arquivo falha logo apos
// uma sequencia de erros de escrita - as vezes e so o driver que travou,
// nao o cartao fisicamente morto. Uma tentativa, sem loop infinito.
bool remontarSD() {
  erroTB("Tentando remontar o SD...");
  SD_MMC.end();
  delay(200);
  bool ok = SD_MMC.begin("/sdcard", true);
  logTB(ok ? "SD remontado" : "Remontagem do SD falhou");
  return ok;
}

String calcularSHA256(const String &caminho) {
  File f = SD_MMC.open(caminho.c_str(), FILE_READ);
  if (!f) {
    erroTB("hash: nao abriu " + caminho + " p/ leitura, tentando remontar");
    if (remontarSD()) f = SD_MMC.open(caminho.c_str(), FILE_READ);
    if (!f) { erroTB("hash: arquivo inacessivel mesmo apos remontar"); return ""; }
  }

  mbedtls_md_context_t ctx;
  const mbedtls_md_info_t *info = mbedtls_md_info_from_type(MBEDTLS_MD_SHA256);
  mbedtls_md_init(&ctx);
  mbedtls_md_setup(&ctx, info, 0);
  mbedtls_md_starts(&ctx);

  uint8_t buf[1024];
  while (f.available()) {
    size_t n = f.read(buf, sizeof(buf));
    if (n == 0) break;
    mbedtls_md_update(&ctx, buf, n);
    yield();
  }
  f.close();

  uint8_t out[32];
  mbedtls_md_finish(&ctx, out);
  mbedtls_md_free(&ctx);

  char hex[65];
  for (int i = 0; i < 32; i++) sprintf(hex + i * 2, "%02x", out[i]);
  hex[64] = 0;
  return String(hex);
}

// =========================================================================
// CAMERA - ligada SO durante a gravacao (medida anti-aquecimento)
// =========================================================================
bool ligarCamera() {
  camera_config_t config;
  config.ledc_channel = LEDC_CHANNEL_0;
  config.ledc_timer   = LEDC_TIMER_0;
  config.pin_d0 = Y2_GPIO_NUM;  config.pin_d1 = Y3_GPIO_NUM;
  config.pin_d2 = Y4_GPIO_NUM;  config.pin_d3 = Y5_GPIO_NUM;
  config.pin_d4 = Y6_GPIO_NUM;  config.pin_d5 = Y7_GPIO_NUM;
  config.pin_d6 = Y8_GPIO_NUM;  config.pin_d7 = Y9_GPIO_NUM;
  config.pin_xclk  = XCLK_GPIO_NUM;  config.pin_pclk  = PCLK_GPIO_NUM;
  config.pin_vsync = VSYNC_GPIO_NUM; config.pin_href  = HREF_GPIO_NUM;
  config.pin_sscb_sda = SIOD_GPIO_NUM; config.pin_sscb_scl = SIOC_GPIO_NUM;
  config.pin_pwdn  = PWDN_GPIO_NUM;  config.pin_reset = RESET_GPIO_NUM;
  config.xclk_freq_hz = 16000000;          // 16 MHz: menos calor que 20 MHz
  config.pixel_format = PIXFORMAT_JPEG;
  config.grab_mode    = CAMERA_GRAB_LATEST;

  if (psramFound()) {
    config.frame_size   = FRAMESIZE_VGA;
    config.jpeg_quality = QUALIDADE_JPEG_VGA;
    config.fb_count     = 2;
    config.fb_location  = CAMERA_FB_IN_PSRAM;
  } else {
    config.frame_size   = FRAMESIZE_QVGA;
    config.jpeg_quality = 15;
    config.fb_count     = 1;
    config.fb_location  = CAMERA_FB_IN_DRAM;
  }

  esp_err_t err = esp_camera_init(&config);
  if (err != ESP_OK) {
    erroTB("cam init 0x" + String(err, HEX));
    return false;
  }
  return true;
}

void desligarCamera() {
  esp_camera_deinit();
  pinMode(PWDN_GPIO_NUM, OUTPUT);
  digitalWrite(PWDN_GPIO_NUM, HIGH);   // sensor em power-down: nao esquenta em standby
}

// =========================================================================
// WI-FI - ligado o minimo de tempo possivel
// =========================================================================
bool ligarWiFi() {
  logTB("Wi-Fi...");
  WiFi.persistent(false);
  WiFi.mode(WIFI_STA);
  WiFi.setTxPower(WIFI_POWER_11dBm);     // limita o pico de corrente da antena
  WiFi.begin(WIFI_SSID, WIFI_PASS);

  uint32_t t0 = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - t0 < 15000) delay(250);

  if (WiFi.status() == WL_CONNECTED) { logTB("IP " + WiFi.localIP().toString()); return true; }
  erroTB("sem Wi-Fi");
  return false;
}

void desligarWiFi() {
  WiFi.disconnect(true, true);
  WiFi.mode(WIFI_OFF);
}

// =========================================================================
// UPLOAD PARA O SUPABASE STORAGE (unica conexao de rede desta placa)
// =========================================================================
String uploadSupabase(const String &caminho, const String &nomeRemoto) {
  File f = SD_MMC.open(caminho.c_str(), FILE_READ);
  if (!f) {
    erroTB("SD ilegivel, tentando remontar");
    if (remontarSD()) f = SD_MMC.open(caminho.c_str(), FILE_READ);
    if (!f) { erroTB("SD ilegivel mesmo apos remontar - arquivo pode estar corrompido"); return ""; }
  }
  size_t tamanho = f.size();
  f.close();

  String endpoint = String(SUPABASE_URL) + "/storage/v1/object/" + String(SUPABASE_BUCKET) + "/" + nomeRemoto;
  String urlPublica = String(SUPABASE_URL) + "/storage/v1/object/public/" + String(SUPABASE_BUCKET) + "/" + nomeRemoto;

  // ---- DIAGNOSTICO: rede geral ou so o dominio do Supabase? ----
  {
    String host = String(SUPABASE_URL);
    host.replace("https://", "");
    host.replace("http://", "");
    int barra = host.indexOf('/');
    if (barra > 0) host = host.substring(0, barra);

    WiFiClientSecure testeCtrl; testeCtrl.setInsecure(); testeCtrl.setTimeout(8000);
    bool okCtrl = testeCtrl.connect("www.google.com", 443);
    logTB(String("[DIAG] controle google.com:443: ") + (okCtrl ? "OK" : "FALHOU"));
    testeCtrl.stop();

    WiFiClientSecure testeAlvo; testeAlvo.setInsecure(); testeAlvo.setTimeout(8000);
    bool okAlvo = testeAlvo.connect(host.c_str(), 443);
    logTB("[DIAG] alvo " + host + ":443: " + (okAlvo ? "OK" : "FALHOU"));
    testeAlvo.stop();

    logTB("[DIAG] RSSI wifi: " + String(WiFi.RSSI()) + "dBm | heap: " + String(ESP.getFreeHeap()));

    if (!okCtrl && !okAlvo) logTB("[DIAG] rede geral instavel agora (hotspot?), nao e so o Supabase");
    else if (okCtrl && !okAlvo) logTB("[DIAG] so o dominio do Supabase falhou - possivel DNS/instabilidade pontual daquele host");
  }

  for (uint8_t tentativa = 1; tentativa <= TENTATIVAS_UPLOAD; tentativa++) {
    logTB("Upload " + String(tentativa) + "/" + String(TENTATIVAS_UPLOAD));
    uint32_t t0Upload = millis();

    File arq = SD_MMC.open(caminho.c_str(), FILE_READ);
    if (!arq) return "";

    WiFiClientSecure cliente;
    cliente.setInsecure();               // TODO: fixar o root CA do Supabase em producao
    cliente.setTimeout(20000);

    HTTPClient http;
    http.setTimeout(20000);
    http.setReuse(false);
    if (!http.begin(cliente, endpoint)) { arq.close(); continue; }
    http.addHeader("Authorization", "Bearer " + String(SUPABASE_KEY));
    http.addHeader("apikey", String(SUPABASE_KEY));
    http.addHeader("Content-Type", "video/x-msvideo");
    http.addHeader("x-upsert", "true");

    int codigo = http.sendRequest("POST", &arq, tamanho);
    arq.close();
    http.end();

    if (codigo == 200 || codigo == 201) {
      uint32_t ms = millis() - t0Upload;
      logTB("Upload OK: " + String(tamanho / 1024) + "KB em " + String(ms / 1000) + "s (" +
            String(ms ? (uint32_t)((uint64_t)tamanho * 1000ULL / 1024ULL / ms) : 0) + "KB/s)");
      return urlPublica;
    }
    erroTB("HTTP " + String(codigo));
    delay(1500);
  }
  return "";
}

// =========================================================================
// FLUXO DE ENCERRAMENTO
// =========================================================================
void finalizarEEnviar(uint32_t duracaoMs) {
  uint32_t fpsReal = aviFinalizar(duracaoMs);
  uint32_t bytes   = AVI_HDR_SIZE + aviMoviBytes + 8 + aviFrames * 16;
  TBeam.println("ACK_STOP");
  logTB(String(aviFrames) + "f @" + String(fpsReal) + "fps");

  logTB("Hash...");
  String hash = calcularSHA256(caminhoArquivo);

  TBeam.flush();
  delay(400);                            // estabilizacao eletrica antes do radio

  String url = "";
  if (ligarWiFi()) {
    url = uploadSupabase(caminhoArquivo, nomeArquivo);
  }
  desligarWiFi();

  // Uma unica linha com tudo o que a T-Beam precisa para montar o registro.
  String r = "RESULT:{";
  r += "\"ok\":";        r += (url.length() ? "true" : "false");
  r += ",\"arquivo\":\""; r += nomeArquivo;   r += "\"";
  r += ",\"url\":\"";     r += url;           r += "\"";
  r += ",\"sha256\":\"";  r += hash;          r += "\"";
  r += ",\"bytes\":";     r += String(bytes);
  r += ",\"frames\":";    r += String(aviFrames);
  r += ",\"fps\":";       r += String(fpsReal);
  r += ",\"dur_ms\":";    r += String(duracaoMs);
  r += "}";
  TBeam.println(r);

  if (url.length()) {
    TBeam.println("ACK_UPLOAD_DONE");
    // arquivo preservado no SD de proposito: e a copia local da evidencia
  } else {
    erroTB("upload falhou - arquivo mantido no SD");
  }
}

// =========================================================================
// SETUP
// =========================================================================
void setup() {
#if DESATIVAR_BROWNOUT
  WRITE_PERI_REG(RTC_CNTL_BROWN_OUT_REG, 0);
#endif

  Serial.begin(115200);
  TBeam.setRxBufferSize(1024);
  TBeam.begin(115200, SERIAL_8N1, CAM_RX_PIN, CAM_TX_PIN);
  delay(300);

  logTB("Boot modulo captura");

  // ---- DIAGNOSTICO: por que a resolucao/fps ficaram baixos? ----
  logTB(String("PSRAM: ") + (psramFound() ? "OK detectada" : "NAO DETECTADA (isso explica a baixa qualidade!)"));
  if (psramFound()) {
    logTB("PSRAM livre: " + String(ESP.getFreePsram() / 1024) + "KB");
  }
  logTB("Heap livre: " + String(ESP.getFreeHeap() / 1024) + "KB");
  logTB("CPU freq: " + String(ESP.getCpuFreqMHz()) + "MHz");

  if (!SD_MMC.begin("/sdcard", true)) {    // true = 1-bit, libera GPIO 12/13
    erroTB("SD nao montou");
  } else {
    uint64_t livre = SD_MMC.totalBytes() - SD_MMC.usedBytes();
    logTB("SD ok, livre " + String((uint32_t)(livre / (1024ULL * 1024ULL))) + "MB");

    // ---- DIAGNOSTICO: velocidade real de escrita no cartao ----
    File teste = SD_MMC.open("/teste_vel.bin", "w");
    if (teste) {
      uint8_t buf[4096];
      memset(buf, 0xAA, sizeof(buf));
      uint32_t t0 = millis();
      const int blocos = 256;   // 256 * 4KB = 1MB
      for (int i = 0; i < blocos; i++) teste.write(buf, sizeof(buf));
      teste.flush();
      uint32_t dt = millis() - t0;
      teste.close();
      SD_MMC.remove("/teste_vel.bin");
      float kbs = dt > 0 ? (blocos * 4096.0f / 1024.0f) / (dt / 1000.0f) : 0;
      logTB("Velocidade SD: " + String((int)kbs) + "KB/s (1MB em " + String(dt) + "ms)");
    } else {
      erroTB("Nao consegui testar velocidade do SD");
    }
  }

  desligarCamera();                        // standby frio
  desligarWiFi();
  logTB("Pronto (standby)");
}

// =========================================================================
// LOOP
// =========================================================================
void loop() {
  // ---------- comandos da T-Beam ----------
  if (TBeam.available() > 0) {
    String msg = TBeam.readStringUntil('\n');
    msg.trim();

    if (msg.startsWith("TS:")) {
      carimboTempo = msg.substring(3);     // AAAAMMDDTHHMMSSZ
    }
    else if (msg == "PING") {
      TBeam.println("PONG");
    }
    else if (msg == "START" && !gravando) {
      uint64_t livre = SD_MMC.totalBytes() - SD_MMC.usedBytes();
      if (livre < RESERVA_SD_BYTES) { erroTB("SD cheio"); return; }

      if (carimboTempo.length() >= 15) {
        nomeArquivo = "evid_" + carimboTempo.substring(0, 8) + "_" + carimboTempo.substring(9, 15) + ".avi";
      } else {
        nomeArquivo = "evid_semhora_" + String(millis()) + ".avi";
      }
      caminhoArquivo = "/" + nomeArquivo;

      if (!ligarCamera()) return;

      sensor_t *s = esp_camera_sensor_get();
      uint16_t w = 640, h = 480;
      if (s && s->status.framesize == FRAMESIZE_QVGA) { w = 320; h = 240; }

      if (!aviIniciar(caminhoArquivo, w, h)) { erroTB("nao criou AVI"); desligarCamera(); return; }

      gravando       = true;
      inicioGravacao = millis();
      proximoFrame   = millis();
      TBeam.println("ACK_START");
      logTB("REC " + nomeArquivo);
    }
    else if (msg == "STOP" && gravando) {
      gravando = false;
      uint32_t dur = millis() - inicioGravacao;
      desligarCamera();
      finalizarEEnviar(dur);
    }
  }

  // ---------- captura com cadencia controlada ----------
  if (gravando) {
    uint32_t agora = millis();
    if ((int32_t)(agora - proximoFrame) >= 0) {
      proximoFrame += (1000UL / FPS_ALVO);
      if ((int32_t)(agora - proximoFrame) > 500) proximoFrame = agora;   // recupera atraso

      camera_fb_t *fb = esp_camera_fb_get();
      if (!fb) {
        erroTB("frame perdido");
      } else {
        if (aviAdicionarFrame(fb->buf, fb->len)) {
          falhasSDSeguidas = 0;   // escreveu com sucesso, zera o contador
        } else {
          falhasSDSeguidas++;
          erroTB("falha escrita SD (" + String(falhasSDSeguidas) + "/" + String(MAX_FALHAS_SD_SEGUIDAS) + ")");
        }
        esp_camera_fb_return(fb);
      }
    }

    // Disjuntor: o SD parou de aceitar escrita (cartao/filesystem com
    // problema). Insistir so gera centenas de linhas de log inuteis, atrasa
    // o atendimento do comando STOP, e o arquivo final provavelmente vai
    // sair corrompido de qualquer jeito. Melhor cortar AGORA com o que ja
    // foi gravado do que continuar batendo numa escrita que nao vai voltar
    // a funcionar sozinha.
    if (falhasSDSeguidas >= MAX_FALHAS_SD_SEGUIDAS) {
      erroTB("SD parou de responder - cortando gravacao (" + String(aviFrames) + " frames salvos ate aqui)");
      gravando = false;
      falhasSDSeguidas = 0;
      desligarCamera();
      finalizarEEnviar(millis() - inicioGravacao);
    }

    // cortes automaticos de seguranca
    uint32_t dur = millis() - inicioGravacao;
    if (dur > MAX_DURACAO_MS || aviMoviBytes > MAX_BYTES_ARQUIVO) {
      logTB("Corte automatico");
      gravando = false;
      desligarCamera();
      finalizarEEnviar(dur);
    }
  }
}
