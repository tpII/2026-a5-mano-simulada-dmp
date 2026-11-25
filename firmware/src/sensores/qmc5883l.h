#pragma once
#include <Arduino.h>

extern float magX, magY, magZ;

void alinearMag(float &x, float &y, float &z);
bool magIniciar();
bool magLeer();
float yawDesdeMag(float roll, float pitch);