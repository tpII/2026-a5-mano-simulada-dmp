#include "calibracion_mag.h"
#include "../config.h"
#include <Preferences.h>

    static Preferences prefs;

float magOffset[3] = {0, 0, 0};
float magScale[3] = {1, 1, 1};

static float magMin[3] = {32767, 32767, 32767};
static float magMax[3] = {-32768, -32768, -32768};

bool magCalibrando = false;
static uint32_t magInicioCal = 0;
static const uint32_t MAG_TIEMPO_CAL = 20000; // 20 segundos

void magGuardarCalibracion()
{
    prefs.begin("mag_cal", false);
    prefs.putBytes("offset", magOffset, sizeof(magOffset));
    prefs.putBytes("scale", magScale, sizeof(magScale));
    prefs.putBool("valido", true);
    prefs.end();
    Serial.println("Calibracion del magnetometro guardada en NVS.");
}

bool magCargarCalibracion()
{
    prefs.begin("mag_cal", true);
    bool valido = prefs.getBool("valido", false);
    if (valido)
    {
        prefs.getBytes("offset", magOffset, sizeof(magOffset));
        prefs.getBytes("scale", magScale, sizeof(magScale));
    }
    prefs.end();

    if (valido)
    {
        Serial.println("Calibracion del magnetometro cargada desde NVS:");
        for (int i = 0; i < 3; i++)
        {
            Serial.printf("  Eje %d: Offset = %.2f | Scale = %.4f\n", i, magOffset[i], magScale[i]);
        }
    }
    else
    {
        Serial.println("Sin calibracion previa en NVS. Usando valores por defecto.");
    }
    return valido;
}

void magComenzarCalibracion()
{
    for (int i = 0; i < 3; i++)
    {
        magMin[i] = 32767;
        magMax[i] = -32768;
    }

    magInicioCal = millis();
    magCalibrando = true;

    Serial.println("\n=== CALIBRACION MAGNETOMETRO ===");
    Serial.println("Girar el guante lentamente en TODAS las direcciones.");
    Serial.println("Duracion: 20 segundos.");
}

void magFinalizarCalibracion()
{
    magCalibrando = false;

    float radio[3];

    for (int i = 0; i < 3; i++)
    {
        magOffset[i] = (magMax[i] + magMin[i]) / 2.0f;
        radio[i] = (magMax[i] - magMin[i]) / 2.0f;
    }

    if (radio[0] < 100 || radio[1] < 100 || radio[2] < 100)
    {
        Serial.println("ERROR: calibracion insuficiente.");
        Serial.println("Hay que girar el sensor en los tres ejes.");
        return;
    }

    float radioPromedio = (radio[0] + radio[1] + radio[2]) / 3.0f;

    for (int i = 0; i < 3; i++)
    {
        magScale[i] = radioPromedio / radio[i];
    }

    Serial.println("\n=== RESULTADOS CALIBRACION ===");

    for (int i = 0; i < 3; i++)
    {
        Serial.printf("Eje %d: Offset = %.2f | Scale = %.4f\n",
                      i, magOffset[i], magScale[i]);
    }
    magGuardarCalibracion();
    filtroIniciado = false;
    Serial.println("Calibracion terminada.");
}

void magActualizarCalibracion(float x, float y, float z)
{
    float v[3] = {x, y, z};

    for (int i = 0; i < 3; i++)
    {
        if (v[i] < magMin[i])
            magMin[i] = v[i];
        if (v[i] > magMax[i])
            magMax[i] = v[i];
    }

    if (millis() - magInicioCal >= MAG_TIEMPO_CAL)
    {
        magFinalizarCalibracion();
    }
}