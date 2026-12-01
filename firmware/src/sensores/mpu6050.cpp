#include "mpu6050.h"
#include "I2Cdev.h"
#include "MPU6050_6Axis_MotionApps20.h"

static MPU6050 mpu;
uint8_t fifoBuffer[64];

float factorGiro = 16.4f;
float factorAcel = 16384.0f;

volatile bool paqueteListo = false;
bool dmpListo = false;

volatile uint32_t tIsrUs = 0;
static void IRAM_ATTR isrDmp()
{
    tIsrUs = micros();
    paqueteListo = true;
}

bool mpuIniciar()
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

    mpu.CalibrateAccel(6);
    mpu.CalibrateGyro(6);

    mpu.setDMPEnabled(true);
    pinMode(PIN_INT, INPUT);
    attachInterrupt(digitalPinToInterrupt(PIN_INT), isrDmp, RISING);
    mpu.getIntStatus();

    factorGiro = 131.0f / (1 << mpu.getFullScaleGyroRange());
    factorAcel = 16384.0f / (1 << mpu.getFullScaleAccelRange());
    return true;
}

void mpuRecalibrar()
{
    Serial.println("Recalibrando: no mover el guante...");
    mpu.setDMPEnabled(false);

    mpu.CalibrateAccel(6);
    mpu.CalibrateGyro(6);

    mpu.resetFIFO();
    mpu.setDMPEnabled(true);
    filtroIniciado = false;
}

bool mpuLeerPaquete(Quaternion &dmp, VectorInt16 &aRaw, VectorInt16 &gRaw, uint32_t &tUs)
{
    tUs = tIsrUs;
    if (!mpu.dmpGetCurrentFIFOPacket(fifoBuffer))
        return false;
    mpu.dmpGetQuaternion(&dmp, fifoBuffer);
    mpu.getMotion6(&aRaw.x, &aRaw.y, &aRaw.z, &gRaw.x, &gRaw.y, &gRaw.z);
    return true;
}