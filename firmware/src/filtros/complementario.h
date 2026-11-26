#ifndef COMPLEMENTARIO_H
#define COMPLEMENTARIO_H

#include "../config.h" 

struct Complementario
{
    float q[4];      // cuaternión w, x, y, z
    float errInt[3]; // error integral
};

void complementarioIniciar(Complementario &c, float roll, float pitch, float yaw);

void complementarioActualizar(Complementario &c,
                              const Vec3 &a, const Vec3 &g, const Vec3 &m,
                              bool usarMag, float dt);

#endif