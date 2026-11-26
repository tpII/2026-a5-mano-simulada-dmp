#include "complementario.h"
#include "../matematica/matematica.h"
#include <math.h>

static const float KP_COMP = 2.0f;
static const float KI_COMP = 0.05f;

void complementarioIniciar(Complementario &c, float roll, float pitch, float yaw)
{
    cuatDesdeEuler(roll, pitch, yaw, c.q);
    for (int i = 0; i < 3; i++)
        c.errInt[i] = 0.0f;
}

void complementarioActualizar(Complementario &c,
                              const Vec3 &a, const Vec3 &g, const Vec3 &m,
                              bool usarMag, float dt)
{
    float ax = a.x, ay = a.y, az = a.z;
    float gx = g.x, gy = g.y, gz = g.z;
    float mx = m.x, my = m.y, mz = m.z;
    float *q = c.q;
    float *errInt = c.errInt;

    float ex = 0.0f, ey = 0.0f, ez = 0.0f;

    // 1) Corrección con gravedad (acelerómetro)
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

    // 2) Corrección con campo magnético (solo si usarMag=1)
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
    if (KI_COMP > 0.0f)
    {
        errInt[0] += KI_COMP * ex * dt;
        errInt[1] += KI_COMP * ey * dt;
        errInt[2] += KI_COMP * ez * dt;
        gx += errInt[0];
        gy += errInt[1];
        gz += errInt[2];
    }
    gx += KP_COMP * ex;
    gy += KP_COMP * ey;
    gz += KP_COMP * ez;

    // 4) Integración del cuaternión
    float q0 = q[0], q1 = q[1], q2 = q[2], q3 = q[3];
    float halfDt = 0.5f * dt;
    q[0] += (-q1 * gx - q2 * gy - q3 * gz) * halfDt;
    q[1] += (q0 * gx + q2 * gz - q3 * gy) * halfDt;
    q[2] += (q0 * gy - q1 * gz + q3 * gx) * halfDt;
    q[3] += (q0 * gz + q1 * gy - q2 * gx) * halfDt;

    normalizarCuat(q);
}