#pragma once
#include <Arduino.h>
#include "helper_3dmath.h"

extern uint8_t fifoBuffer[64];
extern volatile bool paqueteListo;
extern bool dmpListo;
extern float sensGiro;
extern float sensAcel;

void calibrarSensor();
bool dmpIniciar();
void recalibrar();
bool dmpLeerPaquete(Quaternion &q, int16_t &axr, int16_t &ayr, int16_t &azr,
                    int16_t &gxr, int16_t &gyr, int16_t &gzr);