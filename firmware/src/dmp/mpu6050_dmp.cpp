#include "mpu6050_dmp.h"
#include "../config.h"
#include "I2Cdev.h"
#include "MPU6050_6Axis_MotionApps20.h"

static MPU6050 mpu;

uint8_t fifoBuffer[64];
volatile bool paqueteListo = false;
bool dmpListo = false;
float sensGiro = 16.4f;
float sensAcel = 16384.0f;

static void IRAM_ATTR isrDmp() { paqueteListo = true; }

void calibrarSensor()
{
    mpu.CalibrateAccel(6);
    mpu.CalibrateGyro(6);
}

bool dmpIniciar()
{
    mpu.initialize();
    if (!mpu.testConnection())
    {
        Serial.println("MPU6050 no responde (revisar cables).");
        return false;
    }

    uint8_t estado = mpu.dmpInitialize();
    if (estado != 0)
    {
        Serial.printf("dmpInitialize fallo, codigo %u\n", estado);
        return false;
    }

    mpu.setXAccelOffset(-1000);
    mpu.setYAccelOffset(-1000);
    mpu.setZAccelOffset(1000);
    mpu.setXGyroOffset(0);
    mpu.setYGyroOffset(0);
    mpu.setZGyroOffset(0);
    calibrarSensor();

    mpu.setDMPEnabled(true);
    pinMode(PIN_INT, INPUT);
    attachInterrupt(digitalPinToInterrupt(PIN_INT), isrDmp, RISING);
    mpu.getIntStatus();

    sensGiro = 131.0f / (1 << mpu.getFullScaleGyroRange());
    sensAcel = 16384.0f / (1 << mpu.getFullScaleAccelRange());
    return true;
}

void recalibrar()
{
    Serial.println("Recalibrando: no mover el guante...");
    mpu.setDMPEnabled(false);
    calibrarSensor();
    mpu.resetFIFO();
    mpu.setDMPEnabled(true);
    filtroIniciado = false;
}

bool dmpLeerPaquete(Quaternion &q, int16_t &axr, int16_t &ayr, int16_t &azr,
                    int16_t &gxr, int16_t &gyr, int16_t &gzr)
{
    if (!mpu.dmpGetCurrentFIFOPacket(fifoBuffer))
        return false;
    mpu.dmpGetQuaternion(&q, fifoBuffer);
    mpu.getMotion6(&axr, &ayr, &azr, &gxr, &gyr, &gzr);
    return true;
}