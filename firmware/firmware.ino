#include <Arduino.h>
#include <Wire.h>
#include "src/config.h"
#include "src/calibracion/calibracion_mag.h"
#include "src/sensores/qmc5883l.h"
#include "src/filtros/filtros.h"
#include "src/sensores/mpu6050.h"
#include "src/comunicacion/wifi_ws.h"

// Variables globales compartidas (config.h)
Modo modo = MODO_COMP;
bool filtroIniciado = false;
bool transmitiendo = true;
bool pedirCalibracion = false;

static uint32_t ultimoUs = 0;
static uint32_t ultimoEnviadoN = 0;

void setup()
{
  Serial.begin(115200);
  Wire.begin(PIN_SDA, PIN_SCL);
  Wire.setClock(400000);

  if (!magIniciar())
    Serial.println("Magnetometro QMC5883L no responde (revisar).");
  else
    magCargarCalibracion();

  Serial.println("Iniciando DMP. No mover el guante (calibracion)...");
  dmpListo = mpuIniciar();
  Serial.println(dmpListo ? "DMP listo." : "DMP NO se pudo iniciar.");

  wifiIniciar();
}

static void procesarPaquete(const Quaternion &dmp, const VectorInt16 &aRaw, const VectorInt16 &gRaw, uint32_t tUs, uint32_t nPaq)
{
  // aceleración a g
  Vec3 a = {aRaw.x / factorAcel, aRaw.y / factorAcel, aRaw.z / factorAcel};
  // velocidad angular a rad/s
  const float conversionRad = (PI / 180.0f) / factorGiro;
  Vec3 w = {gRaw.x * conversionRad, gRaw.y * conversionRad, gRaw.z * conversionRad};

  // dt entre interrupciones consecutivas
  float dt = (uint32_t)(tUs - ultimoUs) * 1e-6f;
  ultimoUs = tUs;

  if (!filtroIniciado)
  {
    filtroIniciar(a);
    filtroIniciado = true;
    return;
  }
  if (dt <= 0.0f || dt > 0.1f)
    return;

  filtroActualizar(a, w, mag, dt);

  if (nPaq % DIVISOR_ENVIO == 0)
      enviarMuestra(dmp, nPaq);
}

void loop()
{
  wsLoop();

  if (pedirCalibracion)
  {
    pedirCalibracion = false;
    mpuRecalibrar();
  }

  if (!dmpListo)
  {
    static uint32_t ultimoAviso = 0;
    if (millis() - ultimoAviso > 2000)
    {
      ultimoAviso = millis();
      enviarError("DMP no iniciado, revisar cables");
    }
    return;
  }

  if (!paqueteListo)
    return;
  paqueteListo = false;

  Quaternion dmp;
  VectorInt16 aRaw, gRaw;
  uint32_t tUs, nPaq;
  if (mpuLeerPaquete(dmp, aRaw, gRaw, tUs, nPaq)) {
    if (!filtroIniciado || modo != MODO_COMP || magCalibrando)
      magLeer();

    procesarPaquete(dmp, aRaw, gRaw, tUs, nPaq);
  }
}