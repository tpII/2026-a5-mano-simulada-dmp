#ifndef DMP_H
#define DMP_H

#include "../config.h"
#include "helper_3dmath.h"

extern uint8_t fifoBuffer[64];

extern volatile bool paqueteListo;
//extern volatile uint32_t tIsrUs;
//extern volatile uint32_t nIsr;
//extern volatile uint16_t paquetesPendientes;

extern bool dmpListo;

extern float factorGiro;
extern float factorAcel;

bool mpuIniciar();
void mpuRecalibrar();
bool mpuLeerPaquete(Quaternion &dmp, VectorInt16 &aRaw, VectorInt16 &gRaw, uint32_t &tUs, uint32_t &nPaq);

#endif