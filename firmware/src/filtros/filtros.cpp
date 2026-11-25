#include "filtros.h"
#include "../config.h"
#include "../matematica.h"
#include "../sensores/qmc5883l.h"
#include <math.h>
#include <string.h>

// Estado interno
static float fRoll = 0, fPitch = 0;
static float fYawComp = 0;
static float fYawMag = 0;

// --- A) Filtro Complementario No Lineal en Cuaterniones (Mahony) ---
float qComp[4] = {1.0f, 0.0f, 0.0f, 0.0f};
float qMag[4] = {1.0f, 0.0f, 0.0f, 0.0f};

float errIntComp[3] = {0.0f, 0.0f, 0.0f};
float errIntMag[3] = {0.0f, 0.0f, 0.0f};

static const float KP_MAHONY = 2.0f;
static const float KI_MAHONY = 0.05f;

void mahonyActualizar(float q[4], float errInt[3],
                      float ax, float ay, float az,
                      float gx, float gy, float gz,
                      float mx, float my, float mz,
                      bool usarMag, float dt)
{
    float ex = 0.0f, ey = 0.0f, ez = 0.0f;

    // 1) Corrección con gravedad (Acelerómetro)
    float normA = sqrtf(ax * ax + ay * ay + az * az);
    if (normA > 0.7f && normA < 1.3f)
    {
        ax /= normA;
        ay /= normA;
        az /= normA;

        float vx = 2.0f * (q[1] * q[3] - q[0] * q[2]);
        float vy = 2.0f * (q[0] * q[1] + q[2] * q[3]);
        float vz = q[0] * q[0] - q[1] * q[1] - q[2] * q[2] + q[3] * q[3];

        ex += (ay * vz - az * vy);
        ey += (az * vx - ax * vz);
        ez += (ax * vy - ay * vx);
    }

    // 2) Corrección con campo magnético (Magnetómetro, solo en modo MAG)
    if (usarMag)
    {
        float normM = sqrtf(mx * mx + my * my + mz * mz);
        if (normM > 0.0f)
        {
            mx /= normM;
            my /= normM;
            mz /= normM;

            float hx = 2.0f * (mx * (0.5f - q[2] * q[2] - q[3] * q[3]) + my * (q[1] * q[2] - q[0] * q[3]) + mz * (q[1] * q[3] + q[0] * q[2]));
            float hy = 2.0f * (mx * (q[1] * q[2] + q[0] * q[3]) + my * (0.5f - q[1] * q[1] - q[3] * q[3]) + mz * (q[2] * q[3] - q[0] * q[1]));
            float bx = sqrtf(hx * hx + hy * hy);
            float bz = 2.0f * (mx * (q[1] * q[3] - q[0] * q[2]) + my * (q[2] * q[3] + q[0] * q[1]) + mz * (0.5f - q[1] * q[1] - q[2] * q[2]));

            float wx = 2.0f * (bx * (0.5f - q[2] * q[2] - q[3] * q[3]) + bz * (q[1] * q[3] - q[0] * q[2]));
            float wy = 2.0f * (bx * (q[1] * q[2] - q[0] * q[3]) + bz * (q[0] * q[1] + q[2] * q[3]));
            float wz = 2.0f * (bx * (q[0] * q[2] + q[1] * q[3]) + bz * (0.5f - q[1] * q[1] - q[2] * q[2]));

            ex += (my * wz - mz * wy);
            ey += (mz * wx - mx * wz);
            ez += (mx * wy - my * wx);
        }
    }

    // 3) Realimentación PI
    if (KI_MAHONY > 0.0f)
    {
        errInt[0] += KI_MAHONY * ex * dt;
        errInt[1] += KI_MAHONY * ey * dt;
        errInt[2] += KI_MAHONY * ez * dt;
        gx += errInt[0];
        gy += errInt[1];
        gz += errInt[2];
    }
    gx += KP_MAHONY * ex;
    gy += KP_MAHONY * ey;
    gz += KP_MAHONY * ez;

    // 4) Integración cinemática del cuaternión
    float q0 = q[0], q1 = q[1], q2 = q[2], q3 = q[3];
    float halfDt = 0.5f * dt;
    q[0] += (-q1 * gx - q2 * gy - q3 * gz) * halfDt;
    q[1] += (q0 * gx + q2 * gz - q3 * gy) * halfDt;
    q[2] += (q0 * gy - q1 * gz + q3 * gx) * halfDt;
    q[3] += (q0 * gz + q1 * gy - q2 * gx) * halfDt;

    normalizarCuat(q);
}

// --- B) Filtro de Kalman 1D (Roll, Pitch y Yaw) ---
void Kalman1D::init(float anguloInicial)
{
    angulo = anguloInicial;
    bias = 0.0f;
    P[0][0] = 0.01f;
    P[0][1] = 0.0f;
    P[1][0] = 0.0f;
    P[1][1] = 0.01f;

    Q_angle = 0.0005f;
    Q_gyro = 0.001f;
    R_measure = 0.20f;
}

float Kalman1D::getAngle(float newAngle, float newRate, float dt)
{
    rate = newRate - bias;
    angulo += dt * rate;

    P[0][0] += dt * (dt * P[1][1] - P[0][1] - P[1][0] + Q_angle);
    P[0][1] -= dt * P[1][1];
    P[1][0] -= dt * P[1][1];
    P[1][1] += Q_gyro * dt;

    float S = P[0][0] + R_measure;
    float K[2];
    K[0] = P[0][0] / S;
    K[1] = P[1][0] / S;

    float y = newAngle - angulo;

    angulo += K[0] * y;
    bias += K[1] * y;

    float P00_temp = P[0][0];
    float P01_temp = P[0][1];

    P[0][0] -= K[0] * P00_temp;
    P[0][1] -= K[0] * P01_temp;
    P[1][0] -= K[1] * P00_temp;
    P[1][1] -= K[1] * P01_temp;

    return angulo;
}

Kalman1D kalmanRoll;
Kalman1D kalmanPitch;
Kalman1D kalmanYaw;

static float kRoll = 0, kPitch = 0, kYaw = 0;

bool kalmanDisponible()
{
    return true;
}

void kalmanIniciar(float rollIni, float pitchIni, float yawIni)
{
    kRoll = rollIni;
    kPitch = pitchIni;
    kYaw = yawIni;

    kalmanRoll.init(kRoll);
    kalmanPitch.init(kPitch);
    kalmanYaw.init(kYaw);
}

void kalmanActualizar(float ax, float ay, float az,
                      float gx, float gy, float gz, float dt)
{
    float normA = sqrtf(ax * ax + ay * ay + az * az);

    if (normA > 0.75f && normA < 1.25f)
    {
        float rollAcc = atan2f(ay, az);
        float pitchAcc = atan2f(-ax, sqrtf(ay * ay + az * az));

        float diffRoll = normalizarAngulo(rollAcc - kalmanRoll.angulo);
        kRoll = normalizarAngulo(kalmanRoll.getAngle(kalmanRoll.angulo + diffRoll, gx, dt));
        kPitch = kalmanPitch.getAngle(pitchAcc, gy, dt);
    }
    else
    {
        kRoll = normalizarAngulo(kRoll + (gx - kalmanRoll.bias) * dt);
        kPitch = kPitch + (gy - kalmanPitch.bias) * dt;
        kalmanRoll.angulo = kRoll;
        kalmanPitch.angulo = kPitch;
    }

    float yawMagRef = yawDesdeMag(kRoll, kPitch);
    float diffYaw = normalizarAngulo(yawMagRef - kalmanYaw.angulo);
    kYaw = normalizarAngulo(kalmanYaw.getAngle(kalmanYaw.angulo + diffYaw, gz, dt));
    kalmanYaw.angulo = kYaw;
}

// --- C) Inicialización y Selección de Salida ---
void filtroIniciar(float ax, float ay, float az)
{
    fRoll = atan2f(ay, az);
    fPitch = atan2f(-ax, sqrtf(ay * ay + az * az));
    fYawMag = yawDesdeMag(fRoll, fPitch);
    fYawComp = fYawMag;

    cuatDesdeEuler(fRoll, fPitch, fYawComp, qComp);
    cuatDesdeEuler(fRoll, fPitch, fYawMag, qMag);
    for (int i = 0; i < 3; i++)
    {
        errIntComp[i] = 0.0f;
        errIntMag[i] = 0.0f;
    }

    kalmanIniciar(fRoll, fPitch, fYawMag);
}

void elegirCuaternionSoftware(float s[4], const char *&nombre)
{
    switch (modo)
    {
    case MODO_COMP:
        memcpy(s, qComp, sizeof(qComp));
        nombre = "comp";
        break;
    case MODO_MAG:
        memcpy(s, qMag, sizeof(qMag));
        nombre = "mag";
        break;
    case MODO_KALMAN:
        cuatDesdeEuler(kRoll, kPitch, kYaw, s);
        nombre = "kalman";
        break;
    }
}