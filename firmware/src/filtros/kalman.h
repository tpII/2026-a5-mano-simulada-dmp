#ifndef KALMAN_H
#define KALMAN_H

#include "../config.h" 

struct Kalman1D
{
    float angulo;
    float bias;
    float w;
    float P[2][2];

    float Q_angulo; // Ruido del proceso de ángulo. Más alto corrige más rápido pero es más ruidoso.
    float Q_bias; // Ruido del proceso de bias. Más alto se adapta más rápido pero puede ser incorrecto.
    float R_measure; // Ruido de la medición (acel o mag segun el angulo). Más alto es menos confiable, el filtro es más suave pero más lento.
};

// Filtro de un solo eje
void kalman1dIniciar(Kalman1D &k, float anguloInicial);
void kalman1dPredecir(Kalman1D &k, float w_leida, float dt);
void kalman1dCorregir(Kalman1D &k, float angulo_leido);

// Filtro completo (roll, pitch y yaw)
void kalmanIniciar(float roll, float pitch, float yaw);
void kalmanActualizar(const Vec3 &a, const Vec3 &w, float dt);
void kalmanCuaternion(float q[4]);

#endif