#pragma once
#include <Arduino.h>

// Pines e I2C
static const int      PIN_SDA  = 21;
static const int      PIN_SCL  = 22;
static const int      PIN_INT  = 23;
static const uint8_t  QMC_ADDR = 0x0D;

// Red propia del ESP32 (Access Point)
static const char*    AP_SSID   = "ManoDMP";
static const char*    AP_PASS   = "mano1234";
static const uint16_t PUERTO_WS = 81;

#if __has_include("../secretos.h")
  #include "../secretos.h"
#elif __has_include("secretos.h")
  #include "secretos.h"
#endif

#ifndef RED_SSID
  #define RED_SSID  ""
  #define RED_CLAVE ""
#endif

static const char*    NOMBRE_MDNS    = "manodmp";
static const uint32_t TIMEOUT_RED_MS = 10000;

// Muestreo y filtro
static const uint8_t DIVISOR_ENVIO = 2;
static const float   ALPHA         = 0.98f;

// Modos de estimación
enum Modo { MODO_COMP, MODO_MAG, MODO_KALMAN };
extern Modo modo;

// Flags de estado global compartidas entre módulos
extern bool filtroIniciado;
extern bool transmitiendo;
extern bool pedirCalibracion;