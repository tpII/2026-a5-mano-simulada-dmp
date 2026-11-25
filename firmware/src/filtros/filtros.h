#pragma once
#include <Arduino.h>

struct Kalman1D
{
    float angulo;
    float bias;
    float rate;
    float P[2][2];

    float Q_angle;
    float Q_gyro;
    float R_measure;

    void init(float anguloInicial = 0.0f);
    float getAngle(float newAngle, float newRate, float dt);
};

extern Kalman1D kalmanRoll;
extern Kalman1D kalmanPitch;
extern Kalman1D kalmanYaw;

extern float qComp[4];
extern float qMag[4];
extern float errIntComp[3];
extern float errIntMag[3];

void mahonyActualizar(float q[4], float errInt[3],
                      float ax, float ay, float az,
                      float gx, float gy, float gz,
                      float mx, float my, float mz,
                      bool usarMag, float dt);

bool kalmanDisponible();
void kalmanIniciar(float rollIni, float pitchIni, float yawIni);
void kalmanActualizar(float ax, float ay, float az,
                      float gx, float gy, float gz, float dt);

void filtroIniciar(float ax, float ay, float az);
void elegirCuaternionSoftware(float s[4], const char *&nombre);