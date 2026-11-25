#include "qmc5883l.h"
#include "../config.h"
#include "../calibracion/calibracion_mag.h"
#include <Wire.h>
#include <math.h>

float magX = 0, magY = 0, magZ = 0;

void alinearMag(float &x, float &y, float &z)
{ /*
float xm = x , ym = y;
x = -ym;
y =  xm;*/
}

bool magIniciar()
{
    Wire.beginTransmission(QMC_ADDR);
    Wire.write(0x0B);
    Wire.write(0x01);
    if (Wire.endTransmission() != 0)
        return false;
    Wire.beginTransmission(QMC_ADDR);
    Wire.write(0x09);
    Wire.write(0x19);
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

    float x = (int16_t)((b[1] << 8) | b[0]);
    float y = (int16_t)((b[3] << 8) | b[2]);
    float z = (int16_t)((b[5] << 8) | b[4]);

    if (magCalibrando)
    {
        magActualizarCalibracion(x, y, z);
        return false;
    }

    x -= magOffset[0];
    y -= magOffset[1];
    z -= magOffset[2];

    x *= magScale[0];
    y *= magScale[1];
    z *= magScale[2];

    alinearMag(x, y, z);

    magX = x;
    magY = y;
    magZ = z;

    return true;
}

float yawDesdeMag(float roll, float pitch)
{
    float cr = cosf(roll), sr = sinf(roll), cp = cosf(pitch), sp = sinf(pitch);
    float xh = magX * cp + sp * (sr * magY + cr * magZ);
    float yh = cr * magY - sr * magZ;
    return atan2f(-yh, xh);
}