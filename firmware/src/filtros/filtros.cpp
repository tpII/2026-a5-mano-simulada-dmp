#include "filtros.h"
#include "complementario.h"
#include "kalman.h"
#include "../sensores/qmc5883l.h"
#include <string.h>

static Complementario compSimple; // sin magnetómetro
static Complementario compMag;    // con magnetómetro

void filtroIniciar(const Vec3 &a)
{
    float roll = atan2f(a.y, a.z);
    float pitch = atan2f(-a.x, sqrtf(a.y * a.y + a.z * a.z));
    float yaw = yawDesdeMag(roll, pitch);

    complementarioIniciar(compSimple, roll, pitch, 0.0f);
    complementarioIniciar(compMag, roll, pitch, yaw);
    kalmanIniciar(roll, pitch, yaw);
}

void filtroActualizar(const Vec3 &a, const Vec3 &w, const Vec3 &m, float dt)
{
    switch (modo)
    {
    case MODO_COMP:
        complementarioActualizar(compSimple, a, w, m, false, dt);
        break;
    case MODO_MAG:
        complementarioActualizar(compMag, a, w, m, true, dt);
        break;
    case MODO_KALMAN:
        kalmanActualizar(a, w, dt);
        break;
    }
}

void filtroCambiarModo(Modo nuevo)
{
    if (nuevo == modo)
        return;
    modo = nuevo;
    filtroIniciado = false; // el próximo paquete reinicia los filtros desde el sensor
}

void elegirCuaternionSoftware(float s[4])
{
    switch (modo)
    {
    case MODO_COMP:
        memcpy(s, compSimple.q, sizeof(compSimple.q));
        break;
    case MODO_MAG:
        memcpy(s, compMag.q, sizeof(compMag.q));
        break;
    case MODO_KALMAN:
        kalmanCuaternion(s);
        break;
    }
}