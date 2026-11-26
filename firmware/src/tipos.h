#ifndef TIPOS_H
#define TIPOS_H

// Modos de estimación
enum Modo { MODO_COMP, MODO_MAG, MODO_KALMAN };

// Vector para datos
struct Vec3
{
    float x, y, z;
};

#endif