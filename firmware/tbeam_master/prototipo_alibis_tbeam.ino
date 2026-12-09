// =========================================================================
// ALIBIS - MODULO MESTRE (TTGO T-BEAM)
// -------------------------------------------------------------------------
// Esta placa assumiu o papel de CEREBRO e de REGISTRADOR. Ela tem o AXP192
// (gerenciamento de energia proprio) e bateria 18650 acoplada, entao e ela
// quem paga o custo de rede dos metadados. A ESP32-CAM ficou so com o que
// nao da para tirar dela: capturar e subir o binario que esta no SD dela.
//
// RESPONSABILIDADES:
//   - botao / OLED / maquina de estados
//   - GPS (posicao, satelites, HDOP, altitude e HORA UTC REAL)
//   - bateria real lida do AXP192 (tensao + percentual + carregando)
//   - autenticacao anonima no Firebase e gravacao no Firestore
//   - fila de pendencias em NVS: se a rede cair, o registro nao se perde
//
// REGRA DE OURO DE ENERGIA: os dois radios NUNCA ligam juntos. A T-Beam so
// liga o Wi-Fi dela depois de receber RESULT: (ou seja, depois que a CAM ja
// desligou o dela).
// =========================================================================

#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>
#include <TinyGPS++.h>
#include <ArduinoJson.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <Preferences.h>
#include "mbedtls/base64.h"
#include "secrets.h"

// -------------------------------------------------------------------------
// LOG POR BLUETOOTH - para depurar em campo, sem PC e sem cabo.
// Espelha tudo que iria pro monitor serial USB tambem para um terminal
// Bluetooth no celular (app "Serial Bluetooth Terminal" ou similar).
// Deixe em 1 enquanto estiver caçando o problema do GPS a campo; depois de
// resolvido, pode voltar para 0 - o Bluetooth ligado o tempo todo consome
// energia e compete com o radio Wi-Fi, o que nao e ideal para uso final.
// -------------------------------------------------------------------------
// DESLIGADO por padrao: no ESP32 classico (nao e o S3), Bluetooth classico
// (Bluedroid) + WiFi com TLS ao mesmo tempo estoura a memoria disponivel.
// Sintoma confirmado em campo: o BT nem fica visivel pro celular, e as
// chamadas HTTPS ao Firestore passam a falhar com HTTP -1 (erro de conexao,
// nao de credencial) assim que o BT e ligado. So ative para depuracao
// pontual sabendo desse limite - nao deixe ligado em uso normal.
#define ATIVAR_BT_DEBUG 0
#if ATIVAR_BT_DEBUG
  #include "BluetoothSerial.h"
  #if !defined(CONFIG_BT_ENABLED) || !defined(CONFIG_BLUEDROID_ENABLED)
    #error Bluetooth classico nao habilitado nesta placa/config do ESP32. Va em Tools > Partition Scheme e escolha uma opcao com Bluetooth, ou desative ATIVAR_BT_DEBUG.
  #endif
  BluetoothSerial SerialBT;
#endif

// ================= PINOS =================================================
#define BOTAO_IO38      38
#define GPS_RX_PIN      34
#define GPS_TX_PIN      12
#define CAM_RX_PIN      13   // <- TX 12 da ESP32-CAM
#define CAM_TX_PIN      14   // -> RX 13 da ESP32-CAM

#define SCREEN_WIDTH    128
#define SCREEN_HEIGHT    64
#define OLED_RESET       -1
#define SCREEN_ADDRESS 0x3C

// ================= AXP192 ================================================
#define AXP192_ADDR        0x34
#define AXP_REG_POWER      0x00
#define AXP_REG_MODE       0x01
#define AXP_REG_OUTPUT     0x12
#define AXP_REG_ADC_EN1    0x82
#define AXP_REG_BATVOLT_H  0x78
#define AXP_REG_BATVOLT_L  0x79

Adafruit_SSD1306 display(SCREEN_WIDTH, SCREEN_HEIGHT, &Wire, OLED_RESET);
TinyGPSPlus gps;

// gps.satellites.value() (da sentenca GGA) so conta satelites USADOS NO FIX
// - fica em 0 ate a primeira posicao travar, entao nao serve pra saber se
// o modulo esta "vendo" candidatos no ceu. Quem responde isso e a sentenca
// GSV ("satelites em vista"). Diferentes modulos/firmwares falam GPGSV
// (so GPS) ou GNGSV (GPS+GLONASS combinados) - escutamos os dois.
TinyGPSCustom satsVistaGP(gps, "GPGSV", 3);
TinyGPSCustom satsVistaGN(gps, "GNGSV", 3);
HardwareSerial GPS_Serial(1);
HardwareSerial CAM_Serial(2);
Preferences prefs;

// ================= MAQUINA DE ESTADOS ====================================
enum Estado { OCIOSO, AGUARDANDO_ACK, GRAVANDO, CAM_PROCESSANDO, ENVIANDO_META, FALHA };
Estado estado = OCIOSO;

String  statusOLED        = "Iniciando...";
uint32_t ultimoRefresh    = 0;
uint32_t entradaEstado    = 0;
uint32_t ultimaRetentativa= 0;
String   ultimoStatusRede = "aguardando";   // mostrado no OLED, atualizado a cada tentativa
uint32_t inicioGravacaoMs = 0;        // quando a CAM confirmou o START
uint32_t timeoutCamMs     = 180000;   // quanto esperar o RESULT da CAM (ajustado pela duracao do video)

// Contexto capturado no instante do START (nao no do STOP):
double   latInicio = 0, lngInicio = 0;
double   altInicio = 0;
uint32_t satsInicio = 0;
double   hdopInicio = 0;
String   horaInicio = "";
float    batTensaoInicio = 0;
uint8_t  batPctInicio = 0;

// logBT() e satelitesEmVista() ficam AQUI de proposito, depois do enum
// Estado e de todos os tipos usados em assinaturas de funcao mais abaixo
// (ex: mudarEstado(Estado,...)). O Arduino IDE gera os prototypes
// automaticos de todas as funcoes do arquivo e os insere logo ANTES da
// primeira definicao de funcao que encontrar no texto - se qualquer funcao
// ficasse acima do enum Estado, o prototype de mudarEstado() seria inserido
// antes do enum existir, e o compilador erraria com "Estado nao declarado".
// NAO mova nenhuma funcao para cima do enum Estado.
int satelitesEmVista() {
  int a = atoi(satsVistaGP.value());
  int b = atoi(satsVistaGN.value());
  return (a > b) ? a : b;   // o que estiver reportando mais recente/maior
}

void logBT(const String &msg) {
  Serial.println(msg);
#if ATIVAR_BT_DEBUG
  SerialBT.println(msg);
#endif
}

// ---- DIAGNOSTICO DO GPS ----
// Estes contadores respondem a pergunta "o problema e energia/fiacao ou e
// so falta de sinal de satelite?": se gpsBytesTotal fica em 0, o modulo nao
// esta nem mandando NMEA pela UART (energia ou fio). Se bytes chegam mas
// nunca vira fix, o modulo esta vivo e so falta ceu aberto / antena.
uint32_t gpsBytesTotal   = 0;
uint32_t gpsUltimoByteMs = 0;
uint32_t gpsUltimoLogMs  = 0;
uint32_t gpsUltimaVistaMs = 0;   // ultima vez que sats_em_vista foi > 0 (0 = nunca viu nenhum)

void gpsLerDisponiveis() {
  while (GPS_Serial.available()) {
    gps.encode(GPS_Serial.read());
    gpsBytesTotal++;
    gpsUltimoByteMs = millis();
  }
}

// ================= AXP192 ================================================
uint8_t axpLer(uint8_t reg) {
  Wire.beginTransmission(AXP192_ADDR);
  Wire.write(reg);
  Wire.endTransmission();
  Wire.requestFrom(AXP192_ADDR, 1);
  return Wire.available() ? Wire.read() : 0;
}
void axpEscrever(uint8_t reg, uint8_t val) {
  Wire.beginTransmission(AXP192_ADDR);
  Wire.write(reg);
  Wire.write(val);
  Wire.endTransmission();
}

void i2cScan() {
  logBT("[I2C] Procurando dispositivos no barramento (SDA=21, SCL=22)...");
  uint8_t achados = 0;
  for (uint8_t addr = 1; addr < 127; addr++) {
    Wire.beginTransmission(addr);
    if (Wire.endTransmission() == 0) {
      logBT("[I2C]   encontrado em 0x" + String(addr, HEX) +
                      (addr == AXP192_ADDR ? "  <- AXP192 (energia)" :
                       addr == SCREEN_ADDRESS ? "  <- OLED" : ""));
      achados++;
    }
  }
  if (achados == 0) logBT("[I2C]   NENHUM dispositivo respondeu - barramento com problema");
  if (achados > 0 && achados < 2) logBT("[I2C]   Atencao: esperava achar AXP192 (0x34) E o OLED (0x3C)");
}

void axpIniciar() {
  Wire.begin(21, 22);
  delay(10);
  i2cScan();

  // Liga LDO3 (GPS) e LDO2 junto - em algumas revisoes do T-Beam a LNA da
  // antena do GPS e alimentada pela LDO2, entao ligar so a LDO3 deixa o
  // modulo "meio ligado": ele recebe alimentacao principal mas sem o bias
  // da antena, o que pode se comportar como se estivesse morto.
  uint8_t antes = axpLer(AXP_REG_OUTPUT);
  axpEscrever(AXP_REG_OUTPUT, antes | 0x08 | 0x04);   // bit3=LDO3(GPS) bit2=LDO2
  axpEscrever(AXP_REG_ADC_EN1, 0xFF);                 // habilita os ADCs (tensao da bateria)
  delay(50);

  uint8_t depois = axpLer(AXP_REG_OUTPUT);
  logBT("[AXP] REG 0x12 antes=0x" + String(antes, HEX) + " depois=0x" + String(depois, HEX));
  bool ldo3_ok = (depois & 0x08) != 0;
  bool ldo2_ok = (depois & 0x04) != 0;
  logBT(String("[AXP] LDO3(GPS): ") + (ldo3_ok ? "LIGADA" : "FALHOU AO LIGAR - confira I2C/AXP192") +
                  " | LDO2: " + (ldo2_ok ? "LIGADA" : "falhou"));
}

float axpTensaoBateria() {
  uint16_t h = axpLer(AXP_REG_BATVOLT_H);
  uint16_t l = axpLer(AXP_REG_BATVOLT_L) & 0x0F;
  return (((h << 4) | l) * 1.1f) / 1000.0f;   // 12 bits, 1.1 mV por LSB
}

bool axpCarregando() { return (axpLer(AXP_REG_MODE) & 0x40) != 0; }
bool axpBateriaPresente() { return (axpLer(AXP_REG_MODE) & 0x20) != 0; }

// Curva aproximada de 18650 Li-ion em repouso.
uint8_t axpPercentual(float v) {
  const float tab[][2] = {{3.20f,0},{3.50f,10},{3.65f,25},{3.75f,50},{3.90f,75},{4.05f,90},{4.20f,100}};
  if (v <= tab[0][0]) return 0;
  for (uint8_t i = 1; i < 7; i++) {
    if (v < tab[i][0]) {
      float f = (v - tab[i-1][0]) / (tab[i][0] - tab[i-1][0]);
      return (uint8_t)(tab[i-1][1] + f * (tab[i][1] - tab[i-1][1]));
    }
  }
  return 100;
}

// ================= HORA REAL (do GPS, nao do millis) =====================
// O codigo antigo mandava millis() como "timestamp". Millis e o tempo desde
// o boot: nao prova absolutamente nada. O GPS ja entrega hora atomica UTC.
bool horaValida() {
  return gps.date.isValid() && gps.time.isValid() && gps.date.year() > 2020;
}

String horaCompacta() {              // AAAAMMDDTHHMMSSZ (para nome de arquivo)
  if (!horaValida()) return "";
  char b[20];
  sprintf(b, "%04d%02d%02dT%02d%02d%02dZ", gps.date.year(), gps.date.month(), gps.date.day(),
          gps.time.hour(), gps.time.minute(), gps.time.second());
  return String(b);
}

String horaISO() {                   // RFC3339, aceito pelo Firestore como timestamp
  if (!horaValida()) return "";
  char b[25];
  sprintf(b, "%04d-%02d-%02dT%02d:%02d:%02dZ", gps.date.year(), gps.date.month(), gps.date.day(),
          gps.time.hour(), gps.time.minute(), gps.time.second());
  return String(b);
}

// ================= OLED ==================================================
// Painel de debug: 4 blocos fixos, nessa ordem -> Estado, GPS, Bateria, Rede.
// "ultimoStatusRede" e atualizado em ligarWiFi() e nos pontos de envio, para
// a tela sempre mostrar o resultado da ULTIMA tentativa de rede, nao um
// status generico.
void desenhar(const String &msg) {
  statusOLED = msg;
  logBT("[OLED] " + msg);   // DIAGNOSTICO: sempre loga, mesmo quando o desenho fisico e pulado

  // Throttle do redesenho FISICO: uma enxurrada de erros repetidos (ex: SD
  // falhando dezenas de vezes por segundo na CAM) nao deve virar dezenas de
  // escritas I2C na tela por segundo - isso rouba tempo da UART bem na hora
  // que a CAM mais precisa de resposta rapida a um STOP. So redesenha de
  // verdade se a mensagem mudou OU se ja passou um tempo minimo.
  static String ultimaMsgDesenhada = "";
  static uint32_t ultimoDesenhoMs = 0;
  bool mesmaMsg = (msg == ultimaMsgDesenhada);
  if (mesmaMsg && (millis() - ultimoDesenhoMs < 400)) return;
  ultimaMsgDesenhada = msg;
  ultimoDesenhoMs = millis();

  float v = axpTensaoBateria();
  bool temBateria = axpBateriaPresente();

  display.clearDisplay();
  display.setTextSize(1);
  display.setTextColor(SSD1306_WHITE);
  display.setCursor(0, 0);
  display.println("== ALIBIS SYSTEM ==");

  // --- Estado ---
  display.print("Est: ");
  switch (estado) {
    case OCIOSO:          display.println("STANDBY");   break;
    case AGUARDANDO_ACK:  display.println("INICIANDO"); break;
    case GRAVANDO:        display.println("REC *");     break;
    case CAM_PROCESSANDO: display.println("UPLOAD CAM");break;
    case ENVIANDO_META:   display.println("REGISTRO");  break;
    case FALHA:           display.println("FALHA");     break;
  }

  // --- GPS (uma linha resumida) ---
  display.print("GPS ");
  if (gps.location.isValid()) {
    display.println("FIX " + String(gps.satellites.value()) + "sat");
  } else if (gpsBytesTotal == 0) {
    display.println("SEM DADOS (fio/AXP)");
  } else if (millis() - gpsUltimoByteMs > 3000) {
    display.println("PAROU DE FALAR");
  } else {
    int ev = satelitesEmVista();
    display.println("buscando " + String(ev) + "sat vista");
  }

  // --- Bateria (com deteccao de presenca real) ---
  display.print("Bat: ");
  if (!temBateria) {
    display.println("SEM CELULA (so USB)");
  } else {
    display.print(axpPercentual(v)); display.print("% ");
    display.print(v, 2); display.print("V");
    display.println(axpCarregando() ? " CARR" : "");
  }

  // --- Rede / ultimo envio ---
  display.print("Rede: ");
  display.println(ultimoStatusRede.length() > 16 ? ultimoStatusRede.substring(0, 16) : ultimoStatusRede);

  uint8_t pend = prefs.getUChar("qtd", 0);
  if (pend) { display.print("Pendentes: "); display.println(pend); }

  display.println("-------------------");
  display.println(msg.length() > 21 ? msg.substring(0, 21) : msg);
  display.display();
}

void mudarEstado(Estado novo, const String &msg) {
  estado = novo;
  entradaEstado = millis();
  desenhar(msg);
}

// ================= WI-FI =================================================
bool ligarWiFi() {
  logBT("[WIFI] Conectando a " + String(WIFI_SSID) + "...");
  WiFi.persistent(false);
  WiFi.mode(WIFI_STA);
  WiFi.setTxPower(WIFI_POWER_11dBm);   // mesma reducao de pico de corrente feita na CAM
  WiFi.begin(WIFI_SSID, WIFI_PASS);
  uint32_t t0 = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - t0 < 15000) {
    delay(200);
    gpsLerDisponiveis();   // nao perde o GPS enquanto espera
  }
  bool ok = WiFi.status() == WL_CONNECTED;
  if (ok) { logBT("[WIFI] Conectado, IP " + WiFi.localIP().toString()); ultimoStatusRede = "WiFi OK"; }
  else    { logBT("[WIFI] FALHOU apos 15s (status=" + String(WiFi.status()) + ")"); ultimoStatusRede = "WiFi falhou"; }
  return ok;
}
void desligarWiFi() {
  WiFi.disconnect(true, true);
  WiFi.mode(WIFI_OFF);
}

// ================= FIREBASE: AUTENTICACAO ANONIMA ========================
// O codigo antigo escrevia no Firestore SEM nenhum token, o que so funciona
// com as regras totalmente abertas (qualquer pessoa na internet poderia
// apagar as evidencias). Com o login anonimo da para fechar as regras em:
//   allow create: if request.auth != null;
//   allow update, delete: if false;   // evidencia nao se edita nem se apaga
String idToken = "";
uint32_t tokenExpiraEm = 0;

// Le o payload do token (JWT) e mostra para qual PROJETO Firebase ele foi
// emitido. Se for diferente do FIREBASE_PROJECT_ID, o Firestore trata o
// pedido como "sem login" e responde 403 mesmo com regras corretas.
void diagnosticarToken(const String &jwt) {
  int p1 = jwt.indexOf('.');
  int p2 = (p1 >= 0) ? jwt.indexOf('.', p1 + 1) : -1;
  if (p1 < 0 || p2 < 0) { logBT("[AUTH] token em formato inesperado"); return; }
  String b64 = jwt.substring(p1 + 1, p2);
  b64.replace('-', '+');
  b64.replace('_', '/');
  while (b64.length() % 4) b64 += '=';
  unsigned char saida[700];
  size_t olen = 0;
  int r = mbedtls_base64_decode(saida, sizeof(saida) - 1, &olen,
                                (const unsigned char *)b64.c_str(), b64.length());
  if (r != 0) { logBT("[AUTH] nao consegui decodificar o token (erro " + String(r) + ")"); return; }
  saida[olen] = 0;
  DynamicJsonDocument d(1024);
  if (deserializeJson(d, (const char *)saida)) { logBT("[AUTH] payload do token invalido"); return; }
  String aud  = d["aud"] | "?";
  String prov = d["firebase"]["sign_in_provider"] | "?";
  logBT("[AUTH] token emitido para o projeto '" + aud + "' (login: " + prov + ")");
  logBT("[AUTH] FIREBASE_PROJECT_ID no secrets.h: '" + String(FIREBASE_PROJECT_ID) + "'");
  if (aud != String(FIREBASE_PROJECT_ID))
    logBT("[AUTH] >>> PROJETOS DIFERENTES: a API key e o Project ID nao sao do mesmo projeto!");
}

bool autenticar() {
  if (idToken.length() && millis() < tokenExpiraEm) return true;

  logBT("[AUTH] heap_livre=" + String(ESP.getFreeHeap()) + " wifi_status=" + String(WiFi.status()));

  // ---- DIAGNOSTICO: e a rede/firewall ou e o Bluetooth atrapalhando? ----
  // Testa uma conexao HTTPS de controle com um host que praticamente nunca
  // esta bloqueado (google.com) e outra com o host real que estamos usando.
  // Se a de controle tambem falhar, o problema e a rede (firewall/bloqueio
  // de porta 443 para dominios desconhecidos). Se so a do Google APIs
  // falhar, o dominio especifico esta sendo filtrado. Se as duas passarem
  // aqui mas o POST real falhar mais na frente, o suspeito principal vira
  // o Bluetooth ligado ao mesmo tempo (ATIVAR_BT_DEBUG).
  {
    WiFiClientSecure testeCtrl; testeCtrl.setInsecure(); testeCtrl.setTimeout(8000);
    bool okCtrl = testeCtrl.connect("www.google.com", 443);
    logBT(String("[AUTH][DIAG] conexao de controle (google.com:443): ") + (okCtrl ? "OK" : "FALHOU"));
    testeCtrl.stop();

    WiFiClientSecure testeAlvo; testeAlvo.setInsecure(); testeAlvo.setTimeout(8000);
    bool okAlvo = testeAlvo.connect("identitytoolkit.googleapis.com", 443);
    logBT(String("[AUTH][DIAG] conexao com identitytoolkit.googleapis.com:443: ") + (okAlvo ? "OK" : "FALHOU"));
    testeAlvo.stop();

    if (!okCtrl && !okAlvo) {
      logBT("[AUTH][DIAG] Ate o dominio de controle falhou -> suspeite da REDE (firewall/filtro), nao das credenciais");
    } else if (okCtrl && !okAlvo) {
      logBT("[AUTH][DIAG] Controle passou mas o dominio do Firebase falhou -> esse dominio especifico esta sendo bloqueado nessa rede");
    } else if (okCtrl && okAlvo) {
      logBT("[AUTH][DIAG] Ambas conexoes de teste OK -> se o POST real ainda falhar, suspeite do Bluetooth ligado (ATIVAR_BT_DEBUG)");
    }
  }

  WiFiClientSecure cli; cli.setInsecure(); cli.setTimeout(15000);
  HTTPClient http; http.setTimeout(15000);
  String url = "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=" + String(FIREBASE_API_KEY);
  if (!http.begin(cli, url)) { logBT("[AUTH] http.begin() falhou"); return false; }
  http.addHeader("Content-Type", "application/json");

  int cod = http.POST("{\"returnSecureToken\":true}");
  if (cod != 200) { http.end(); logBT("[AUTH] HTTP " + String(cod)); return false; }

  String corpo = http.getString();   // le o corpo inteiro (trata chunked encoding sozinho)
  http.end();

  DynamicJsonDocument doc(2048);
  DeserializationError err = deserializeJson(doc, corpo);
  if (err) {
    logBT("[AUTH] JSON invalido: " + String(err.c_str()));
    logBT("[AUTH] corpo bruto (ate 150 chars): " + corpo.substring(0, 150));
    return false;
  }

  idToken = doc["idToken"].as<String>();
  tokenExpiraEm = millis() + 50UL * 60UL * 1000UL;   // token vale 1h; renova em 50 min
  logBT("[AUTH] token obtido");
  diagnosticarToken(idToken);
  return idToken.length() > 0;
}

// ================= FIRESTORE =============================================
bool enviarFirestore(const String &payload) {
  if (!autenticar()) return false;

  WiFiClientSecure cli; cli.setInsecure(); cli.setTimeout(20000);
  HTTPClient http; http.setTimeout(20000);
  String url = "https://firestore.googleapis.com/v1/projects/" + String(FIREBASE_PROJECT_ID) +
               "/databases/(default)/documents/" + String(FIRESTORE_COLLECTION);
  if (!http.begin(cli, url)) return false;
  http.addHeader("Content-Type", "application/json");
  http.addHeader("Authorization", "Bearer " + idToken);

  int cod = http.POST(payload);
  String corpo = (cod > 0) ? http.getString() : String("");
  http.end();
  logBT("[FIRESTORE] HTTP " + String(cod));
  if (cod != 200 && cod != 201) {
    // O Firestore explica o motivo no corpo da resposta (ex: "Missing or
    // insufficient permissions" = regras de seguranca recusaram).
    logBT("[FIRESTORE] motivo: " + corpo.substring(0, 220));
  }
  return (cod == 200 || cod == 201);
}

// ---- helpers para o formato tipado do Firestore --------------------------
void campoStr(JsonObject f, const char *k, const String &v) { f[k]["stringValue"]    = v; }
void campoNum(JsonObject f, const char *k, double v)        { f[k]["doubleValue"]    = v; }
void campoInt(JsonObject f, const char *k, long v)          { f[k]["integerValue"]   = String(v); }
void campoBool(JsonObject f, const char *k, bool v)         { f[k]["booleanValue"]   = v; }
void campoTs(JsonObject f, const char *k, const String &v)  { f[k]["timestampValue"] = v; }

// -------------------------------------------------------------------------
// ENVIO EM LOTE PARA O RELATORIO DE 25/09 - "campo com seu nome"
// -------------------------------------------------------------------------
// Manda 8 documentos ao Firestore, um por integrante do grupo, cada um com
// os dados reais do dispositivo no momento do envio (posicao se houver fix,
// bateria, hora) mais o campo extra "nome". Nao mexe no fluxo de gravacao
// nem no botao de panico - e disparado so por comando de texto.
const char *NOMES_EQUIPE[] = {
  "Artur Borges de Carvalho",
  "Danilo Henrique Bonini",
  "Douglas Santos Exel",
  "Guilherme Freitas de Oliveira",
  "Joao Luiz Lima Vilar",
  "Maryelle Araujo de Goes",
  "Pedro Henrique Vidal da Silva",
  "Pedro Sales Lima"
};
const int QTD_NOMES_EQUIPE = 8;

String montarPayloadNome(const String &nome, int indice) {
  DynamicJsonDocument doc(1024);
  JsonObject f = doc.createNestedObject("fields");

  campoStr(f, "nome", nome);
  campoStr(f, "device_id", DEVICE_ID);
  campoInt(f, "indice_lote", indice);
  campoStr(f, "origem", "relatorio_25_09");

  campoBool(f, "gps_valido", gps.location.isValid());
  campoNum(f, "latitude",  gps.location.isValid() ? gps.location.lat() : 0.0);
  campoNum(f, "longitude", gps.location.isValid() ? gps.location.lng() : 0.0);

  float v = axpTensaoBateria();
  campoNum(f, "bateria_v",   v);
  campoInt(f, "bateria_pct", axpPercentual(v));

  String hora = horaISO();
  if (hora.length()) campoTs(f, "hora_utc", hora);
  campoBool(f, "hora_confiavel", hora.length() > 0);

  String s;
  serializeJson(doc, s);
  return s;
}

void enviarLoteRelatorio() {
  logBT("[LOTE] Iniciando envio de " + String(QTD_NOMES_EQUIPE) + " registros para o Firestore...");
  mudarEstado(ENVIANDO_META, "Enviando lote...");

  if (!ligarWiFi()) {
    logBT("[LOTE] Sem Wi-Fi, abortando");
    mudarEstado(OCIOSO, "Lote falhou (Wi-Fi)");
    return;
  }

  int sucesso = 0;
  for (int i = 0; i < QTD_NOMES_EQUIPE; i++) {
    String nome = NOMES_EQUIPE[i];
    String payload = montarPayloadNome(nome, i + 1);
    bool ok = enviarFirestore(payload);
    logBT("[LOTE] " + String(i + 1) + "/" + String(QTD_NOMES_EQUIPE) + " " + nome +
                    " -> " + (ok ? "OK" : "FALHOU"));
    if (ok) sucesso++;
    delay(1200);   // garante timestamps distintos e nao martela o Firestore
  }

  desligarWiFi();
  logBT("[LOTE] Concluido: " + String(sucesso) + "/" + String(QTD_NOMES_EQUIPE) + " enviados com sucesso");
  mudarEstado(OCIOSO, "Lote: " + String(sucesso) + "/" + String(QTD_NOMES_EQUIPE));
}

String montarPayload(JsonDocument &res) {
  DynamicJsonDocument doc(2048);
  JsonObject f = doc.createNestedObject("fields");

  campoStr(f, "device_id", DEVICE_ID);
  campoStr(f, "arquivo",   res["arquivo"].as<String>());
  campoStr(f, "video_url", res["url"].as<String>());
  campoStr(f, "sha256",    res["sha256"].as<String>());
  campoStr(f, "algoritmo_hash", "SHA-256");
  campoStr(f, "status",    res["ok"].as<bool>() ? "enviado" : "pendente_no_dispositivo");

  campoInt(f, "bytes",     res["bytes"].as<long>());
  campoInt(f, "frames",    res["frames"].as<long>());
  campoInt(f, "fps",       res["fps"].as<long>());
  campoInt(f, "duracao_ms",res["dur_ms"].as<long>());

  campoNum(f, "latitude",  latInicio);
  campoNum(f, "longitude", lngInicio);
  campoNum(f, "altitude_m",altInicio);
  campoNum(f, "hdop",      hdopInicio);
  campoInt(f, "satelites", satsInicio);
  campoBool(f,"gps_valido", satsInicio > 0 && (latInicio != 0 || lngInicio != 0));

  campoNum(f, "bateria_v",   batTensaoInicio);
  campoInt(f, "bateria_pct", batPctInicio);
  campoBool(f,"carregando",  axpCarregando());

  if (horaInicio.length()) {
    campoTs(f, "hora_inicio_utc", horaInicio);
    campoBool(f, "hora_confiavel", true);
  } else {
    campoBool(f, "hora_confiavel", false);     // sem fix: a hora NAO e prova
  }
  String s;
  serializeJson(doc, s);
  return s;
}

// ================= FILA DE PENDENCIAS (NVS) ==============================
// Se o Wi-Fi cair na hora de registrar, o metadado fica salvo na flash e e
// reenviado sozinho quando houver rede. Evidencia sem registro e evidencia
// perdida.
#define MAX_PENDENTES 5

void guardarPendente(const String &payload) {
  uint8_t qtd = prefs.getUChar("qtd", 0);
  if (qtd >= MAX_PENDENTES) return;
  prefs.putString(("p" + String(qtd)).c_str(), payload);
  prefs.putUChar("qtd", qtd + 1);
}

void tentarReenviarPendentes() {
  uint8_t qtd = prefs.getUChar("qtd", 0);
  if (qtd == 0) return;
  if (!ligarWiFi()) { desligarWiFi(); return; }

  uint8_t restantes = 0;
  for (uint8_t i = 0; i < qtd; i++) {
    String p = prefs.getString(("p" + String(i)).c_str(), "");
    if (!p.length()) continue;
    if (enviarFirestore(p)) {
      prefs.remove(("p" + String(i)).c_str());
    } else {
      prefs.putString(("p" + String(restantes)).c_str(), p);
      restantes++;
    }
  }
  prefs.putUChar("qtd", restantes);
  desligarWiFi();
}

// ================= TRATAMENTO DO RESULT DA CAM ===========================
void processarResultado(const String &json) {
  DynamicJsonDocument res(1024);
  if (deserializeJson(res, json)) {
    logBT("[META] RESULT invalido, JSON nao decodificou: " + json);
    mudarEstado(FALHA, "RESULT invalido");
    return;
  }

  logBT("[META] Registrando metadados no Firestore...");
  mudarEstado(ENVIANDO_META, "Registrando...");
  String payload = montarPayload(res);

  bool ok = false;
  if (ligarWiFi()) ok = enviarFirestore(payload);
  desligarWiFi();

  if (ok) {
    logBT("[META] Registro concluido com sucesso");
    ultimoStatusRede = "Firestore OK";
    mudarEstado(OCIOSO, res["ok"].as<bool>() ? "Evidencia OK" : "Video pendente SD");
  } else {
    logBT("[META] Falhou - guardando na fila para reenvio");
    ultimoStatusRede = "Firestore falhou";
    guardarPendente(payload);
    mudarEstado(OCIOSO, "Salvo p/ reenvio");
  }
}

// ================= SETUP =================================================
void setup() {
  Serial.begin(115200);
#if ATIVAR_BT_DEBUG
  bool btOk = SerialBT.begin("ALIBIS-Debug");
  Serial.println(String("[BT] SerialBT.begin() -> ") + (btOk ? "OK" : "FALHOU") +
                  " | heap_livre=" + String(ESP.getFreeHeap()));
  if (btOk) logBT("[BT] Bluetooth ativo - parear com 'ALIBIS-Debug' e abrir um terminal serial no celular");
#endif
  pinMode(BOTAO_IO38, INPUT_PULLUP);

  axpIniciar();
  prefs.begin("alibis", false);

  GPS_Serial.begin(9600, SERIAL_8N1, GPS_RX_PIN, GPS_TX_PIN);
  CAM_Serial.setRxBufferSize(1024);
  CAM_Serial.begin(115200, SERIAL_8N1, CAM_RX_PIN, CAM_TX_PIN);

  if (display.begin(SSD1306_SWITCHCAPVCC, SCREEN_ADDRESS)) {
    display.clearDisplay();
    display.setTextSize(1);
    display.setTextColor(SSD1306_WHITE);
    display.setCursor(0, 0);
    display.println("ALIBIS System");
    display.println("Mestre + registro");
    display.display();
  }

  desligarWiFi();
  delay(800);
  logBT("--- ALIBIS MASTER ---");
  mudarEstado(OCIOSO, "Aguardando botao");
}

// ================= LOOP ==================================================
void loop() {
  // 0) Comando de texto via USB Serial ou Bluetooth - so "RELATORIO" existe
  // por enquanto, e so funciona com o sistema ocioso (nao interfere em
  // nenhuma gravacao ou envio em andamento).
  String cmd = "";
  if (Serial.available()) cmd = Serial.readStringUntil('\n');
#if ATIVAR_BT_DEBUG
  if (cmd.length() == 0 && SerialBT.available()) cmd = SerialBT.readStringUntil('\n');
#endif
  cmd.trim();
  if (cmd.length() > 0) {
    if (cmd.equalsIgnoreCase("RELATORIO")) {
      if (estado == OCIOSO) {
        enviarLoteRelatorio();
      } else {
        logBT("[LOTE] Ignorado - sistema ocupado (estado atual != OCIOSO)");
      }
    } else if (cmd.equalsIgnoreCase("PENDENTES")) {
      if (estado == OCIOSO) {
        logBT("[FILA] Pendentes na fila: " + String(prefs.getUChar("qtd", 0)) + " - reenviando agora...");
        tentarReenviarPendentes();
        logBT("[FILA] Restam: " + String(prefs.getUChar("qtd", 0)));
        desenhar("Fila: " + String(prefs.getUChar("qtd", 0)) + " restam");
      } else {
        logBT("[FILA] Ignorado - sistema ocupado");
      }
    } else if (cmd.equalsIgnoreCase("LIMPAR")) {
      prefs.putUChar("qtd", 0);
      logBT("[FILA] Fila de pendentes zerada");
      desenhar("Fila zerada");
    } else {
      logBT("[CMD] Comando desconhecido: " + cmd);
    }
  }

  // 1) GPS sempre
  gpsLerDisponiveis();

  // Heartbeat de diagnostico a cada 5s - nao depende de nada dar certo pra aparecer
  if (millis() - gpsUltimoLogMs > 5000) {
    gpsUltimoLogMs = millis();
    int emVista = satelitesEmVista();
    if (emVista > 0) gpsUltimaVistaMs = millis();
    logBT("[GPS] bytes_total=" + String(gpsBytesTotal) +
                    " sats_no_fix=" + String(gps.satellites.value()) +
                    " sats_em_vista=" + String(emVista) +
                    " fix=" + String(gps.location.isValid() ? "SIM" : "nao") +
                    " checksums_falhos=" + String(gps.failedChecksum()) +
                    " ultimo_byte_ha_ms=" + String(gpsBytesTotal ? millis() - gpsUltimoByteMs : 0));
    if (gpsBytesTotal == 0) {
      logBT("[GPS] ZERO bytes recebidos desde o boot - isso e energia/fiacao, nao e falta de satelite");
    } else if (gpsUltimaVistaMs == 0 && millis() > 90000) {
      // NUNCA enxergou um satelite sequer desde o boot: ai sim suspeita de antena.
      logBT("[GPS] Falando direitinho (checksums OK) mas NUNCA viu nenhum satelite em 90s+ - "
            "suspeite da ANTENA (conector u.FL solto/danificado), nao de energia/fiacao");
    } else if (emVista == 0 && gpsUltimaVistaMs != 0) {
      // Ja viu satelites antes: a antena funciona. Oscilar 0-3 e sinal marginal (ceu obstruido).
      logBT("[GPS] Sinal oscilando (ja viu satelites antes = antena OK). Procure ceu mais aberto e fique parado.");
    } else if (emVista > 0 && !gps.location.isValid()) {
      logBT("[GPS] Ve " + String(emVista) + " satelite(s), ainda sem fix - normal levar ate alguns minutos, aguarde");
    }
  }

  // 2) Botao (so age quando o sistema esta em estado estavel)
  static bool anterior = HIGH;
  bool atual = digitalRead(BOTAO_IO38);
  if (anterior == HIGH && atual == LOW) {
    delay(50);
    if (digitalRead(BOTAO_IO38) == LOW) {

      if (estado == OCIOSO || estado == FALHA) {
        // congela o contexto do INICIO da gravacao
        latInicio  = gps.location.isValid() ? gps.location.lat() : 0.0;
        lngInicio  = gps.location.isValid() ? gps.location.lng() : 0.0;
        altInicio  = gps.altitude.isValid() ? gps.altitude.meters() : 0.0;
        hdopInicio = gps.hdop.isValid() ? gps.hdop.hdop() : 0.0;
        satsInicio = gps.satellites.value();
        horaInicio = horaISO();
        batTensaoInicio = axpTensaoBateria();
        batPctInicio    = axpPercentual(batTensaoInicio);

        String ts = horaCompacta();
        if (ts.length()) CAM_Serial.println("TS:" + ts);
        CAM_Serial.println("START");
        mudarEstado(AGUARDANDO_ACK, "Enviado START");
      }
      else if (estado == GRAVANDO) {
        CAM_Serial.println("STOP");
        mudarEstado(CAM_PROCESSANDO, "Enviado STOP");
      }
      // durante CAM_PROCESSANDO / ENVIANDO_META o botao e ignorado de proposito
    }
  }
  anterior = atual;

  // 3) Mensagens da ESP32-CAM
  if (CAM_Serial.available() > 0) {
    String m = CAM_Serial.readStringUntil('\n');
    m.trim();
    if (m.length()) logBT("[CAM] " + m);

    if      (m == "ACK_START")      { inicioGravacaoMs = millis(); timeoutCamMs = 180000;
                                              mudarEstado(GRAVANDO, "Gravando no SD"); }
    else if (m == "ACK_STOP")       {
      // O upload leva muito mais tempo que a gravacao (medido: ~20 KB/s no hotspot,
      // video VGA ~220 KB/s => ~11 s de upload por segundo gravado). Espera
      // 2 min + 12 s por segundo gravado, no maximo 15 min.
      uint32_t durS = (millis() - inicioGravacaoMs) / 1000;
      timeoutCamMs = 120000UL + 12000UL * durS;
      if (timeoutCamMs > 900000UL) timeoutCamMs = 900000UL;
      logBT("[CAM] gravou ~" + String(durS) + "s -> aguardo ate " + String(timeoutCamMs / 1000) + "s pelo upload");
      mudarEstado(CAM_PROCESSANDO, "Finalizando AVI");
    }
    else if (m == "ACK_UPLOAD_DONE")  logBT("[CAM] upload no Supabase confirmado");
    else if (m.startsWith("RESULT:")) processarResultado(m.substring(7));
    else if (m.startsWith("ERR:"))    desenhar("E: " + m.substring(4));
    else if (m.startsWith("LOG:"))    desenhar(m.substring(4));
  }

  // 4) Timeouts - a CAM pode ter resetado por falta de energia
  if (estado == AGUARDANDO_ACK && millis() - entradaEstado > 8000)
    mudarEstado(FALHA, "CAM nao respondeu");
  if (estado == CAM_PROCESSANDO && millis() - entradaEstado > timeoutCamMs)
    mudarEstado(FALHA, "Sem resposta da CAM");

  // 5) Reenvio de pendencias, so quando ocioso
  if (estado == OCIOSO && millis() - ultimaRetentativa > 120000) {
    ultimaRetentativa = millis();
    tentarReenviarPendentes();
  }

  // 6) Refresh do display (sem mandar nada pela serial: a CAM nao e mais
  //    incomodada com telemetria durante a gravacao)
  if (millis() - ultimoRefresh > 1000) {
    ultimoRefresh = millis();
    desenhar(statusOLED);
  }
}
