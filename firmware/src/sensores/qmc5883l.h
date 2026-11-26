#ifndef QMC5883L_H
#define QMC5883L_H

#include "../config.h"
extern Vec3 mag;

bool magIniciar();
bool magLeer();
float yawDesdeMag(float roll, float pitch);

#endif