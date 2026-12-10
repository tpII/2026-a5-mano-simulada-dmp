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

/*
void kalmanIniciar(float roll, float pitch, float yaw)
{
    kalman1dIniciar(kalmanRoll, roll);
    kalman1dIniciar(kalmanPitch, pitch);
    kalman1dIniciar(kalmanYaw, yaw);
    //kalmanYaw.R_measure = 9e-5f; // Aumento R_measure porque el magnetómetro es más ruidoso
}

void kalmanActualizar(const Vec3 &a, const Vec3 &g, float dt)
{
    // Predicción: siempre, con el giroscopio directo de cada eje
    kalman1dPredecir(kalmanRoll, g.x, dt);
    kalman1dPredecir(kalmanPitch, g.y, dt);
    kalman1dPredecir(kalmanYaw, g.z, dt);

    kalmanRoll.angulo = normalizarAngulo(kalmanRoll.angulo);
    kalmanYaw.angulo = normalizarAngulo(kalmanYaw.angulo);

    // Corrección de roll y pitch: solo si el acelerómetro mide gravedad
    float normA = sqrtf(a.x * a.x + a.y * a.y + a.z * a.z);

    if (normA > 0.75f && normA < 1.25f)
    {
        float rollAcc = atan2f(a.y, a.z);
        float pitchAcc = atan2f(-a.x, sqrtf(a.y * a.y + a.z * a.z));

        float diffRoll = normalizarAngulo(rollAcc - kalmanRoll.angulo);
        kalman1dCorregir(kalmanRoll, kalmanRoll.angulo + diffRoll);
        kalman1dCorregir(kalmanPitch, pitchAcc);

        kalmanRoll.angulo = normalizarAngulo(kalmanRoll.angulo);
    }

    // Corrección de yaw con el magnetómetro
    float normM = sqrtf(mag.x * mag.x + mag.y * mag.y + mag.z * mag.z);

    if (normM > 0.0f)
    {
        float yawMagRef = yawDesdeMag(kalmanRoll.angulo, kalmanPitch.angulo);
        float diffYaw = normalizarAngulo(yawMagRef - kalmanYaw.angulo);
        kalman1dCorregir(kalmanYaw, kalmanYaw.angulo + diffYaw);

        kalmanYaw.angulo = normalizarAngulo(kalmanYaw.angulo);
    }
}
*/
/*void kalmanActualizar(const Vec3 &a, const Vec3 &w, float dt)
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
}*/
/*
void kalmanCuaternion(float q[4])
{
    cuatDesdeEuler(kalmanRoll.angulo, kalmanPitch.angulo, kalmanYaw.angulo, q);
}*/

static float kq[4]; // cuaternión estimado (w, x, y, z)

// kalmanRoll, kalmanPitch y kalmanYaw pasan a ser los filtros de los ejes X, Y y Z del cuerpo.
// Su "angulo" es el error de orientación (siempre se deja en 0) y su "bias" es el bias del giroscopio.

void kalmanIniciar(float roll, float pitch, float yaw)
{
    cuatDesdeEuler(roll, pitch, yaw, kq);
    kalman1dIniciar(kalmanRoll, 0.0f);
    kalman1dIniciar(kalmanPitch, 0.0f);
    kalman1dIniciar(kalmanYaw, 0.0f);
}

// Corrige un eje con el error medido e y devuelve el ángulo de corrección
static float correccionEje(Kalman1D &k, float e)
{
    k.angulo = 0.0f;
    kalman1dCorregir(k, e);
    float d = k.angulo;
    k.angulo = 0.0f;
    return d;
}

// Rota el cuaternión un ángulo pequeño (dx, dy, dz) en ejes del cuerpo
static void rotarCuat(float dx, float dy, float dz)
{
    float q0 = kq[0], q1 = kq[1], q2 = kq[2], q3 = kq[3];
    kq[0] += 0.5f * (-q1 * dx - q2 * dy - q3 * dz);
    kq[1] += 0.5f * (q0 * dx + q2 * dz - q3 * dy);
    kq[2] += 0.5f * (q0 * dy - q1 * dz + q3 * dx);
    kq[3] += 0.5f * (q0 * dz + q1 * dy - q2 * dx);
    normalizarCuat(kq);
}

// Dirección de la gravedad según el cuaternión (en ejes del cuerpo)
static void gravedadEstimada(float v[3])
{
    v[0] = 2.0f * (kq[1] * kq[3] - kq[0] * kq[2]);
    v[1] = 2.0f * (kq[0] * kq[1] + kq[2] * kq[3]);
    v[2] = kq[0] * kq[0] - kq[1] * kq[1] - kq[2] * kq[2] + kq[3] * kq[3];
}

void kalmanActualizar(const Vec3 &a, const Vec3 &w, float dt)
{
    // 1) Predicción: la covarianza crece siempre; el error esperado es 0
    kalman1dPredecir(kalmanRoll, kalmanRoll.bias, dt);
    kalman1dPredecir(kalmanPitch, kalmanPitch.bias, dt);
    kalman1dPredecir(kalmanYaw, kalmanYaw.bias, dt);

    // 2) Integración del cuaternión con el giro menos el bias
    float gx = w.x - kalmanRoll.bias;
    float gy = w.y - kalmanPitch.bias;
    float gz = w.z - kalmanYaw.bias;
    float q0 = kq[0], q1 = kq[1], q2 = kq[2], q3 = kq[3];
    float mitadDt = 0.5f * dt;
    kq[0] += (-q1 * gx - q2 * gy - q3 * gz) * mitadDt;
    kq[1] += (q0 * gx + q2 * gz - q3 * gy) * mitadDt;
    kq[2] += (q0 * gy - q1 * gz + q3 * gx) * mitadDt;
    kq[3] += (q0 * gz + q1 * gy - q2 * gx) * mitadDt;
    normalizarCuat(kq);

    // 3) Corrección con el acelerómetro (solo si mide gravedad)
    float normA = sqrtf(a.x * a.x + a.y * a.y + a.z * a.z);
    if (normA > 0.75f && normA < 1.25f)
    {
        float ax = a.x / normA, ay = a.y / normA, az = a.z / normA;
        float v[3];
        gravedadEstimada(v);

        float dx = correccionEje(kalmanRoll, ay * v[2] - az * v[1]);
        float dy = correccionEje(kalmanPitch, az * v[0] - ax * v[2]);
        float dz = correccionEje(kalmanYaw, ax * v[1] - ay * v[0]);
        rotarCuat(dx, dy, dz);
    }

    // 4) Corrección de yaw con el magnetómetro
    float normM = sqrtf(mag.x * mag.x + mag.y * mag.y + mag.z * mag.z);
    if (normM > 0.0f)
    {
        float mx = mag.x / normM, my = mag.y / normM, mz = mag.z / normM;

        // campo magnético de referencia (mismo cálculo que el complementario)
        float hx = 2.0f * (mx * (0.5f - kq[2] * kq[2] - kq[3] * kq[3]) + my * (kq[1] * kq[2] - kq[0] * kq[3]) + mz * (kq[1] * kq[3] + kq[0] * kq[2]));
        float hy = 2.0f * (mx * (kq[1] * kq[2] + kq[0] * kq[3]) + my * (0.5f - kq[1] * kq[1] - kq[3] * kq[3]) + mz * (kq[2] * kq[3] - kq[0] * kq[1]));
        float bx = sqrtf(hx * hx + hy * hy);
        float bz = 2.0f * (mx * (kq[1] * kq[3] - kq[0] * kq[2]) + my * (kq[2] * kq[3] + kq[0] * kq[1]) + mz * (0.5f - kq[1] * kq[1] - kq[2] * kq[2]));

        float wx = 2.0f * (bx * (0.5f - kq[2] * kq[2] - kq[3] * kq[3]) + bz * (kq[1] * kq[3] - kq[0] * kq[2]));
        float wy = 2.0f * (bx * (kq[1] * kq[2] - kq[0] * kq[3]) + bz * (kq[0] * kq[1] + kq[2] * kq[3]));
        float wz = 2.0f * (bx * (kq[0] * kq[2] + kq[1] * kq[3]) + bz * (0.5f - kq[1] * kq[1] - kq[2] * kq[2]));

        float em[3] = {my * wz - mz * wy, mz * wx - mx * wz, mx * wy - my * wx};

        // el magnetómetro solo corrige el yaw: se proyecta el error sobre la vertical
        float v[3];
        gravedadEstimada(v);
        float s = em[0] * v[0] + em[1] * v[1] + em[2] * v[2];

        float dx = correccionEje(kalmanRoll, s * v[0]);
        float dy = correccionEje(kalmanPitch, s * v[1]);
        float dz = correccionEje(kalmanYaw, s * v[2]);
        rotarCuat(dx, dy, dz);
    }
}

void kalmanCuaternion(float q[4])
{
    for (int i = 0; i < 4; i++)
        q[i] = kq[i];
}