/*
 * firmware - Mano simulada DMP (ESP32)
 */

#include <Arduino.h>
#include <Wire.h>
#include "src/config.h"
#include "src/calibracion/calibracion_mag.h"
#include "src/sensores/qmc5883l.h"
#include "src/filtros/filtros.h"
#include "src/dmp/mpu6050_dmp.h"
#include "src/comunicacion/wifi_ws.h"

// Variables globales compartidas (declaradas como extern en config.h)
Modo modo = MODO_COMP;
bool filtroIniciado = false;
bool transmitiendo = true;
bool pedirCalibracion = false;

static uint32_t ultimoUs = 0;
static uint32_t contadorPaquetes = 0;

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
  dmpListo = dmpIniciar();
  Serial.println(dmpListo ? "DMP listo." : "DMP NO se pudo iniciar.");

  wifiIniciar();
  kalmanRoll.init();
  kalmanPitch.init();
  kalmanYaw.init();
}

static void procesarPaquete(const Quaternion &q, int16_t axr, int16_t ayr, int16_t azr,
                            int16_t gxr, int16_t gyr, int16_t gzr)
{
  float ax = axr / sensAcel, ay = ayr / sensAcel, az = azr / sensAcel;
  const float aRad = (PI / 180.0f) / sensGiro;
  float gx = gxr * aRad, gy = gyr * aRad, gz = gzr * aRad;
  magLeer();

  uint32_t ahora = micros();
  float dt = (ahora - ultimoUs) * 1e-6f;
  ultimoUs = ahora;

  if (!filtroIniciado)
  {
    filtroIniciar(ax, ay, az);
    filtroIniciado = true;
    return;
  }
  if (dt <= 0.0f || dt > 0.1f)
    return;

  mahonyActualizar(qComp, errIntComp, ax, ay, az, gx, gy, gz, magX, magY, magZ, false, dt);
  mahonyActualizar(qMag, errIntMag, ax, ay, az, gx, gy, gz, magX, magY, magZ, true, dt);
  if (kalmanDisponible())
    kalmanActualizar(ax, ay, az, gx, gy, gz, dt);

  if (++contadorPaquetes % DIVISOR_ENVIO == 0)
    enviarMuestra(q);
}

void loop()
{
  wsLoop();

  if (pedirCalibracion)
  {
    pedirCalibracion = false;
    recalibrar();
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

  Quaternion q;
  int16_t axr, ayr, azr, gxr, gyr, gzr;
  if (dmpLeerPaquete(q, axr, ayr, azr, gxr, gyr, gzr))
  {
    procesarPaquete(q, axr, ayr, azr, gxr, gyr, gzr);
  }
}