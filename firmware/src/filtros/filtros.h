#ifndef FILTROS_H
#define FILTROS_H

#include "../config.h"

void filtroIniciar(const Vec3 &a);

// Actualiza el filtro del modo activo
void filtroActualizar(const Vec3 &a, const Vec3 &g, const Vec3 &m, float dt);

// Cambia de filtro
void filtroCambiarModo(Modo nuevo);

void elegirCuaternionSoftware(float s[4]);

#endif>