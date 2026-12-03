#pragma once
#include <Arduino.h>
#include "helper_3dmath.h"

void wifiIniciar();
void wsLoop();
void enviarError(const char *msg);
void enviarMuestra(const Quaternion &qDmp, uint32_t nPaq);