#pragma once

#include <Arduino.h>

float normalizarAngulo(float a);
void cuatDesdeEuler(float r, float p, float y, float q[4]);
void normalizarCuat(float q[4]);