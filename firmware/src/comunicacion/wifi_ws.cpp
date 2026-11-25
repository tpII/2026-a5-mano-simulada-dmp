#include "wifi_ws.h"
#include "../config.h"
#include "../calibracion/calibracion_mag.h"
#include "../filtros/filtros.h"
#include <WiFi.h>
#include <WebSocketsServer.h>
#include <ESPmDNS.h>

static WebSocketsServer ws(PUERTO_WS);
static uint32_t contadorEnvio = 0;

void enviarError(const char *msg)
{
    char buf[96];
    int n = snprintf(buf, sizeof(buf), "{\"err\":\"%s\"}", msg);
    ws.broadcastTXT(buf, n);
}

static void manejarComando(const char *txt)
{
    if (strstr(txt, "\"iniciar\""))
        transmitiendo = true;
    else if (strstr(txt, "\"detener\""))
        transmitiendo = false;
    else if (strstr(txt, "\"calibrarMag\""))
    {
        magComenzarCalibracion();
    }
    else if (strstr(txt, "\"calibrar\""))
        pedirCalibracion = true;
    else if (strstr(txt, "\"filtro\""))
    {
        if (strstr(txt, "\"comp\""))
            modo = MODO_COMP;
        else if (strstr(txt, "\"mag\""))
            modo = MODO_MAG;
        else if (strstr(txt, "\"kalman\""))
        {
            if (kalmanDisponible())
                modo = MODO_KALMAN;
            else
                enviarError("Kalman todavia no esta implementado");
        }
    }
}

static void eventoWs(uint8_t num, WStype_t tipo, uint8_t *payload, size_t largo)
{
    switch (tipo)
    {
    case WStype_CONNECTED:
        Serial.printf("Cliente %u conectado\n", num);
        break;
    case WStype_DISCONNECTED:
        Serial.printf("Cliente %u desconectado\n", num);
        break;
    case WStype_TEXT:
    {
        char tmp[80];
        size_t n = largo < sizeof(tmp) - 1 ? largo : sizeof(tmp) - 1;
        memcpy(tmp, payload, n);
        tmp[n] = 0;
        manejarComando(tmp);
        break;
    }
    default:
        break;
    }
}

void wifiIniciar()
{
    bool usarRed = strlen(RED_SSID) > 0;
    WiFi.mode(usarRed ? WIFI_AP_STA : WIFI_AP);
    WiFi.softAP(AP_SSID, AP_PASS);

    if (usarRed)
    {
        IPAddress local_IP(192, 168, 0, 11);
        IPAddress gateway(192, 168, 0, 1);
        IPAddress subnet(255, 255, 255, 0);

        if (!WiFi.config(local_IP, gateway, subnet))
        {
            Serial.println("Error al configurar IP estática");
        }
        WiFi.begin(RED_SSID, RED_CLAVE);
        Serial.print("Conectando a ");
        Serial.print(RED_SSID);
        uint32_t t0 = millis();
        while (WiFi.status() != WL_CONNECTED && millis() - t0 < TIMEOUT_RED_MS)
        {
            delay(250);
            Serial.print(".");
        }
        Serial.println();
    }
    WiFi.setSleep(false);

    Serial.print("Red Wi-Fi: ");
    Serial.print(AP_SSID);
    Serial.print("   IP: ");
    Serial.println(WiFi.softAPIP());
    if (usarRed)
    {
        if (WiFi.status() == WL_CONNECTED)
        {
            Serial.print("Conectado a ");
            Serial.print(RED_SSID);
            Serial.print("   IP: ");
            Serial.println(WiFi.localIP());
        }
        else
        {
            Serial.println("No se pudo conectar a tu red; queda solo la red ManoDMP.");
        }
    }

    if (MDNS.begin(NOMBRE_MDNS))
    {
        MDNS.addService("ws", "tcp", PUERTO_WS);
        Serial.printf("Disponible en ws://%s.local:%u\n", NOMBRE_MDNS, PUERTO_WS);
    }

    ws.begin();
    ws.onEvent(eventoWs);
}

void wsLoop()
{
    ws.loop();
}

void enviarMuestra(const Quaternion &qDmp)
{
    if (!transmitiendo || ws.connectedClients() == 0)
        return;

    float s[4];
    const char *nombre;
    elegirCuaternionSoftware(s, nombre);

    char buf[200];
    int n = snprintf(buf, sizeof(buf),
                     "{\"n\":%lu,\"t\":%lu,\"f\":\"%s\",\"dmp\":[%.5f,%.5f,%.5f,%.5f],\"sw\":[%.5f,%.5f,%.5f,%.5f]}",
                     (unsigned long)contadorEnvio++, (unsigned long)millis(), nombre,
                     qDmp.w, qDmp.x, qDmp.y, qDmp.z, s[0], s[1], s[2], s[3]);
    ws.broadcastTXT(buf, n);
}