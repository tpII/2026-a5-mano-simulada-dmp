#ifndef KALMAN_H
#define KALMAN_H

#include "../config.h" 

struct Kalman1D
{
    float angulo;
    float bias;
    float w;
    float P[2][2];

    float Q_angle;
    float Q_gyro;
    float R_measure;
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