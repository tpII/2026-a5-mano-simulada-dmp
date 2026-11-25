#pragma once
#include <Arduino.h>

extern float magOffset[3];
extern float magScale[3];
extern bool magCalibrando;

void magGuardarCalibracion();
bool magCargarCalibracion();
void magComenzarCalibracion();
void magFinalizarCalibracion();
void magActualizarCalibracion(float x, float y, float z);