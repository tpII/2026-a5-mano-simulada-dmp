#ifndef KALMAN_H
#define KALMAN_H

#include "../config.h" 

struct Kalman1D
{
    float angulo;
    float bias;
    float rate;
    float P[2][2];

    float Q_angle;
    float Q_gyro;
    float R_measure;
};

// Filtro de un solo eje
void kalman1dIniciar(Kalman1D &k, float anguloInicial);
float kalman1dActualizar(Kalman1D &k, float nuevoAngulo, float nuevaVelocidad, float dt);

// Filtro completo (roll, pitch y yaw)
void kalmanIniciar(float roll, float pitch, float yaw);
void kalmanActualizar(const Vec3 &a, const Vec3 &g, float dt);
void kalmanCuaternion(float q[4]);

#endif