#include "mpu6050.h"
#include "I2Cdev.h"
#include "MPU6050_6Axis_MotionApps20.h"

static MPU6050 mpu;
uint8_t fifoBuffer[64];

float factorGiro;
float factorAcel;

volatile bool paqueteListo = false;
bool dmpListo = false;

volatile uint32_t tIsrUs = 0;
volatile uint32_t nIsr = 0;
static portMUX_TYPE mux = portMUX_INITIALIZER_UNLOCKED;
static void IRAM_ATTR isrDmp()
{
    portENTER_CRITICAL_ISR(&mux);
    tIsrUs = micros();
    nIsr++;
    paqueteListo = true;
    portEXIT_CRITICAL_ISR(&mux);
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

    factorGiro = 131.0f / (1 << mpu.getFullScaleGyroRange()); // ±2000°/s -> gyroRange=3 -> factorGiro = (2^15) / 2000 = (2^15) / (250*(1<<3))
    factorAcel = 16384.0f / (1 << mpu.getFullScaleAccelRange()); // ±2g - > accelRange=0 -> factorAccel = (2^15) / 2 = (2^15) / (2*(1<<0))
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

bool mpuLeerPaquete(Quaternion &dmp, VectorInt16 &aRaw, VectorInt16 &gRaw, uint32_t &tUs, uint32_t &nPaq)
{
    portENTER_CRITICAL(&mux);
    tUs = tIsrUs;
    nPaq = nIsr;
    portEXIT_CRITICAL(&mux);

    if (!mpu.dmpGetCurrentFIFOPacket(fifoBuffer))
        return false;
        
    mpu.dmpGetQuaternion(&dmp, fifoBuffer);
    mpu.getMotion6(&aRaw.x, &aRaw.y, &aRaw.z, &gRaw.x, &gRaw.y, &gRaw.z);
    return true;
}