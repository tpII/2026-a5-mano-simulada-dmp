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
    k.w = 0.0f;
    k.P[0][0] = 0.01f;
    k.P[0][1] = 0.0f;
    k.P[1][0] = 0.0f;
    k.P[1][1] = 0.01f;

    k.Q_angulo = 3e-7f; //0.0005f;
    k.Q_bias = 9e-7f; //0.001f;
    k.R_measure = 9e-6f; //0.20f;
}
void kalman1dPredecir(Kalman1D &k, float w_leida, float dt)
{
    k.w = w_leida - k.bias;
    k.angulo += dt * k.w;

    k.P[0][0] += dt * (dt * k.P[1][1] - k.P[0][1] - k.P[1][0] + k.Q_angulo);
    k.P[0][1] -= dt * k.P[1][1];
    k.P[1][0] -= dt * k.P[1][1];
    k.P[1][1] += k.Q_bias * dt;
}

void kalman1dCorregir(Kalman1D &k, float angulo_leido)
{
    float S = k.P[0][0] + k.R_measure;
    float K[2];
    K[0] = k.P[0][0] / S;
    K[1] = k.P[1][0] / S;

    float y = angulo_leido - k.angulo;
    k.angulo += K[0] * y;
    k.bias += K[1] * y;

    float p00 = k.P[0][0];
    float p01 = k.P[0][1];
    k.P[0][0] -= K[0] * p00;
    k.P[0][1] -= K[0] * p01;
    k.P[1][0] -= K[1] * p00;
    k.P[1][1] -= K[1] * p01;
}

void kalmanIniciar(float roll, float pitch, float yaw)
{
    kalman1dIniciar(kalmanRoll, roll);
    kalman1dIniciar(kalmanPitch, pitch);
    kalman1dIniciar(kalmanYaw, yaw);
    kalmanYaw.R_measure = 9e-5f; // Aumento R_measure porque el magnetómetro es más ruidoso
}

void kalmanActualizar(const Vec3 &a, const Vec3 &w, float dt)
{    
    float sr = sinf(kalmanRoll.angulo);
    float cr = cosf(kalmanRoll.angulo);
    float sp = sinf(kalmanPitch.angulo);
    float cp = cosf(kalmanPitch.angulo);
    if (cp < 0.1f) cp = 0.1f;          // evita division por cero cerca de pitch = 90 grados
    float tp = sp / cp;

    // Velocidades de Euler
    float rollRate = w.x + sr * tp * w.y + cr * tp * w.z;
    float pitchRate = cr * w.y - sr * w.z;
    float yawRate = (sr * w.y + cr * w.z) / cp;

    // Siempre se predice
    kalman1dPredecir(kalmanRoll, rollRate, dt);
    kalman1dPredecir(kalmanPitch, pitchRate, dt);
    kalman1dPredecir(kalmanYaw, yawRate, dt);

    // Mantener los angulos en rango despues de predecir
    kalmanRoll.angulo = normalizarAngulo(kalmanRoll.angulo);
    kalmanYaw.angulo = normalizarAngulo(kalmanYaw.angulo);
    if (kalmanPitch.angulo > 1.47f) kalmanPitch.angulo = 1.47f;
    if (kalmanPitch.angulo < -1.47f) kalmanPitch.angulo = -1.47f;

    // Corregir roll y pitch solo si el acelerometro mide gravedad
    float aMagnitud = sqrtf(a.x * a.x + a.y * a.y + a.z * a.z);
    if (aMagnitud > 0.75f && aMagnitud < 1.25f)
    {
        float rollAcc = atan2f(a.y, a.z);
        float pitchAcc = atan2f(-a.x, sqrtf(a.y * a.y + a.z * a.z));

        float diffRoll = normalizarAngulo(rollAcc - kalmanRoll.angulo);
        kalman1dCorregir(kalmanRoll, kalmanRoll.angulo + diffRoll);
        kalman1dCorregir(kalmanPitch, pitchAcc);
        kalmanRoll.angulo = normalizarAngulo(kalmanRoll.angulo);
    }

    // Corregir yaw solo si hay lectura de magnetometro
    float mMagnitud = sqrtf(mag.x * mag.x + mag.y * mag.y + mag.z * mag.z);
    if (mMagnitud > 0.0f)
    {
        float yawMagRef = yawDesdeMag(kalmanRoll.angulo, kalmanPitch.angulo);
        float diffYaw = normalizarAngulo(yawMagRef - kalmanYaw.angulo);
        kalman1dCorregir(kalmanYaw, kalmanYaw.angulo + diffYaw);
        kalmanYaw.angulo = normalizarAngulo(kalmanYaw.angulo);
    }
}

void kalmanCuaternion(float q[4])
{
    cuatDesdeEuler(kalmanRoll.angulo, kalmanPitch.angulo, kalmanYaw.angulo, q);
}