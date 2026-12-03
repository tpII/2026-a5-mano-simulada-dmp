#include "wifi_ws.h"
#include "../config.h"
#include "../calibracion/calibracion_mag.h"
#include "../filtros/filtros.h"
#include <WiFi.h>
#include <WebSocketsServer.h>

static WebSocketsServer ws(PUERTO_WS);

void enviarError(const char *msg)
{
    char buf[96];
    int n = snprintf(buf, sizeof(buf), "{\"err\":\"%s\"}", msg);
    ws.broadcastTXT(buf, n);
}

static void manejarComando(const char *txt)
{
    if (strstr(txt, "\"calibrarMag\""))
        magComenzarCalibracion();
    else if (strstr(txt, "\"calibrar\""))
        pedirCalibracion = true;
    else if (strstr(txt, "\"filtro\""))
    {
        if (strstr(txt, "\"comp\""))
            filtroCambiarModo(MODO_COMP);
        else if (strstr(txt, "\"mag\""))
            filtroCambiarModo(MODO_MAG);
        else if (strstr(txt, "\"kalman\""))
            filtroCambiarModo(MODO_KALMAN);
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
    WiFi.mode(WIFI_AP);
    WiFi.softAP(AP_SSID, AP_PASS);
    WiFi.setSleep(false);

    Serial.print("Red Wi-Fi: ");
    Serial.print(AP_SSID);
    Serial.print("   IP: ");
    Serial.println(WiFi.softAPIP());

    ws.begin();
    ws.onEvent(eventoWs);
}

void wsLoop()
{
    ws.loop();
}

static const char *nombreModo()
{
    switch (modo)
    {
    case MODO_COMP:   return "comp";
    case MODO_MAG:    return "mag";
    case MODO_KALMAN: return "kalman";
    default:          return "comp";
    }
}

void enviarMuestra(const Quaternion &qDmp, uint32_t nPaq)
{
    if (ws.connectedClients() == 0)
        return;

    float s[4];
    elegirCuaternionSoftware(s);

    char buf[224];
    int n = snprintf(buf, sizeof(buf),
        "{\"n\":%lu,\"k\":%u,\"t\":%lu,\"f\":\"%s\","
        "\"dmp\":[%.4f,%.4f,%.4f,%.4f],\"sw\":[%.4f,%.4f,%.4f,%.4f]}",
        (unsigned long)nPaq, (unsigned)DIVISOR_ENVIO, (unsigned long)millis(), nombreModo(),
        qDmp.w, qDmp.x, qDmp.y, qDmp.z, s[0], s[1], s[2], s[3]);

    if (n <= 0 || n >= (int)sizeof(buf))
        return;

    ws.broadcastTXT(buf, n);
}