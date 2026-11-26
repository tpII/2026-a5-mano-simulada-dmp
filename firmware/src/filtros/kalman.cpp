#include "kalman.h"
#include "../matematica/matematica.h"
#include "../sensores/qmc5883l.h"
#include <math.h>

static Kalman1D kalmanRoll;
static Kalman1D kalmanPitch;
static Kalman1D kalmanYaw;

void kalman1dIniciar(Kalman1D &k, float anguloInicial)
{
    k.angulo = anguloInicial;
    k.bias = 0.0f;
    k.rate = 0.0f;
    k.P[0][0] = 0.01f;
    k.P[0][1] = 0.0f;
    k.P[1][0] = 0.0f;
    k.P[1][1] = 0.01f;

    k.Q_angle = 0.0005f;
    k.Q_gyro = 0.001f;
    k.R_measure = 0.20f;
}

float kalman1dActualizar(Kalman1D &k, float nuevoAngulo, float nuevaVelocidad, float dt)
{
    k.rate = nuevaVelocidad - k.bias;
    k.angulo += dt * k.rate;

    k.P[0][0] += dt * (dt * k.P[1][1] - k.P[0][1] - k.P[1][0] + k.Q_angle);
    k.P[0][1] -= dt * k.P[1][1];
    k.P[1][0] -= dt * k.P[1][1];
    k.P[1][1] += k.Q_gyro * dt;

    float S = k.P[0][0] + k.R_measure;
    float K[2];
    K[0] = k.P[0][0] / S;
    K[1] = k.P[1][0] / S;

    float y = nuevoAngulo - k.angulo;

    k.angulo += K[0] * y;
    k.bias += K[1] * y;

    float P00_temp = k.P[0][0];
    float P01_temp = k.P[0][1];

    k.P[0][0] -= K[0] * P00_temp;
    k.P[0][1] -= K[0] * P01_temp;
    k.P[1][0] -= K[1] * P00_temp;
    k.P[1][1] -= K[1] * P01_temp;

    return k.angulo;
}

void kalmanIniciar(float roll, float pitch, float yaw)
{
    kalman1dIniciar(kalmanRoll, roll);
    kalman1dIniciar(kalmanPitch, pitch);
    kalman1dIniciar(kalmanYaw, yaw);
}

void kalmanActualizar(const Vec3 &a, const Vec3 &g, float dt)
{
    float normA = sqrtf(a.x * a.x + a.y * a.y + a.z * a.z);

    if (normA > 0.75f && normA < 1.25f)
    {
        float rollAcc = atan2f(a.y, a.z);
        float pitchAcc = atan2f(-a.x, sqrtf(a.y * a.y + a.z * a.z));

        float diffRoll = normalizarAngulo(rollAcc - kalmanRoll.angulo);
        kalman1dActualizar(kalmanRoll, kalmanRoll.angulo + diffRoll, g.x, dt);
        kalman1dActualizar(kalmanPitch, pitchAcc, g.y, dt);
    }
    else
    {
        kalmanRoll.angulo += (g.x - kalmanRoll.bias) * dt;
        kalmanPitch.angulo += (g.y - kalmanPitch.bias) * dt;
    }
    kalmanRoll.angulo = normalizarAngulo(kalmanRoll.angulo);

    float yawMagRef = yawDesdeMag(kalmanRoll.angulo, kalmanPitch.angulo);
    float diffYaw = normalizarAngulo(yawMagRef - kalmanYaw.angulo);
    kalman1dActualizar(kalmanYaw, kalmanYaw.angulo + diffYaw, g.z, dt);
    kalmanYaw.angulo = normalizarAngulo(kalmanYaw.angulo);
}

void kalmanCuaternion(float q[4])
{
    cuatDesdeEuler(kalmanRoll.angulo, kalmanPitch.angulo, kalmanYaw.angulo, q);
}