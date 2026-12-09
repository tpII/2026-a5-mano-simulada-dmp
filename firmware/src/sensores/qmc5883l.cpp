#include "qmc5883l.h"
#include "../config.h"
#include "../calibracion/calibracion_mag.h"
#include <Wire.h>
#include <math.h>

Vec3 mag = {0, 0, 0};

bool magIniciar()
{
    Wire.beginTransmission(QMC_ADDR);
    Wire.write(0x0B);
    Wire.write(0x01);
    if (Wire.endTransmission() != 0)
        return false;
    Wire.beginTransmission(QMC_ADDR);
    Wire.write(0x09);
    Wire.write(0x19); // modo continuo, 100Hz, rango ±8G, sobremuestreo 512
    return Wire.endTransmission() == 0;
}

bool magLeer()
{
    Wire.beginTransmission(QMC_ADDR);
    Wire.write(0x00);

    if (Wire.endTransmission(false) != 0)
        return false;

    if (Wire.requestFrom((uint16_t)QMC_ADDR, (size_t)6, true) != 6)
        return false;

    uint8_t b[6];

    for (int i = 0; i < 6; i++)
        b[i] = Wire.read();

    Vec3 v;
    v.x = (int16_t)((b[1] << 8) | b[0]);
    v.y = (int16_t)((b[3] << 8) | b[2]);
    v.z = (int16_t)((b[5] << 8) | b[4]);

    if (magCalibrando)
    {
        magActualizarCalibracion(v.x, v.y, v.z);
        return false;
    }

    v.x = (v.x - magOffset[0]) * magScale[0];
    v.y = (v.y - magOffset[1]) * magScale[1];
    v.z = (v.z - magOffset[2]) * magScale[2];

    mag = v;
    return true;
}

float yawDesdeMag(float roll, float pitch)
{
    float cr = cosf(roll), sr = sinf(roll), cp = cosf(pitch), sp = sinf(pitch);
    float xh = mag.x * cp + sp * (sr * mag.y + cr * mag.z);
    float yh = cr * mag.y - sr * mag.z;
    return atan2f(-yh, xh);
}