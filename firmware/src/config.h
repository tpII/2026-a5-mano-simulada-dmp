#ifndef CONFIG_H
#define CONFIG_H

#include <Arduino.h>
#include "tipos.h"

// Pines e I2C
static const int      PIN_SDA  = 21;
static const int      PIN_SCL  = 22;
static const int      PIN_INT  = 23;
static const uint8_t  QMC_ADDR = 0x0D;

// Red propia del ESP32 (Access Point)
static const char*    AP_SSID   = "ManoDMP";
static const char*    AP_PASS   = "mano1234";
static const uint16_t PUERTO_WS = 81;

// Muestreo y filtro
static const uint8_t DIVISOR_ENVIO = 2;

// Modo 
extern Modo modo;

// Flags de estado global compartidas entre módulos
extern bool filtroIniciado;
extern bool transmitiendo;
extern bool pedirCalibracion;

#endif