1. Firmware

Bugs / cosas que probablemente fallan

- mpuRecalibrar() bloquea el loop varios segundos. CalibrateAccel/Gyro(6) corren sin que wsLoop() atienda nada, y el cliente puede desconectarse por timeout. Conviene enviar {"estado":"calibrando_dmp"} antes y listo_dmp después, y hacer ws.loop() alrededor de la calibración. También falta mpu.getIntStatus() después de resetFIFO() para limpiar el estado de interrupción.

- La calibración del magnetómetro puede quedar colgada para siempre. magFinalizarCalibracion() solo se llama desde magActualizarCalibracion(), que solo se llama desde magLeer() si la lectura I2C anduvo. Si el QMC falla durante la calibración, magCalibrando queda en true. El chequeo de los 20 s debería estar en el loop, no en el camino de lectura.

- transmitiendo está declarada y no se usa. Podrías usarla para pausar el envío desde la UI o borrarla.

- kalman: usa el mismo R_measure para la corrección de yaw con mag que para accel. El mag es bastante más ruidoso, así que un R separado (más alto) probablemente ayude.

- El buffer de enviarMuestra es de 160 bytes y el peor caso anda por ~140. Funciona, pero si agregás un campo (por ejemplo f) vas a quedar justo, y en ese caso el paquete se descarta en silencio.

**resueltos:**
- El n del paquete no sirve para detectar pérdidas. Se incrementa solo cuando se envía, y TCP no pierde paquetes. El contador "Paquetes perdidos" de la UI casi siempre va a dar 0 aunque el firmware descarte muestras (dt > 0.1, FIFO overflow, filtroIniciado=false). Usá contadorPaquetes (el de DMP) como n, así los saltos reflejan pérdidas reales.
- dt se mide con micros() en el loop, no en la interrupción. Si el WiFi demora el loop, dt tiene jitter, y si pasa de 0.1 s se descarta la muestra. Guardá el micros() dentro de la ISR (o usá dt fijo de 1/100 s, porque el DMP entrega a ritmo fijo).
- Alineación de ejes del QMC5883L vs MPU6050 (verificar). En muchos módulos combinados los ejes del magnetómetro no coinciden con los del MPU. En magLeer() no hay ningún remapeo. Si no coinciden, el yaw con mag va a girar al revés o con errores que dependen de la inclinación. Prueba rápida: con el modo "con magnetómetro", rotá solo en yaw y compará el signo y la magnitud con el DMP.

**no me interesan:**
- Aceleración y giro no están sincronizados con el cuaternión DMP. getMotion6() lee los registros actuales, no los del paquete FIFO que dio el cuaternión. Hay un desfase de unos ms que mete ruido justo en la comparación DMP vs software. Es mejor usar dmpGetAccel / dmpGetGyro del mismo fifoBuffer, o al menos asumirlo como fuente de error.
- mpu6050.h usa el guard DMP_H y se llama igual que la librería MPU6050.h. En sistemas case-insensitive puede dar confusiones de include. Renombralo (por ejemplo dmp_imu.h).
- prefs.begin("mag_cal", true) en el primer arranque, con el namespace inexistente, imprime un error de NVS. Es inofensivo pero ensucia el log.
- calibracion_mag: min/max puro es sensible a un solo pico de lectura. Podés filtrar o descartar outliers. Tampoco hay forma de borrar la calibración guardada.
- No se revisa data-ready del QMC (registro 0x06). A 100 Hz de ODR y leyendo en cada paquete DMP podés leer la misma muestra dos veces o una vieja.
- Mahony: el término integral no tiene anti-windup.

---

2. Comunicación (firmware ↔ interfaz)

- El frontend espera mensajes de estado que el firmware nunca manda. conexion.js maneja calibrando_dmp, listo_dmp, calibrando_mag, listo_mag, error_mag, pero wifi_ws.cpp solo tiene enviarError(). Resultado: el aviso "girá el guante..." queda en pantalla para siempre y nunca aparece "calibrado" ni el error. Falta una enviarEstado(const char*) y llamarla desde mpuRecalibrar, magComenzarCalibracion, magFinalizarCalibracion (en sus dos salidas).

**resueltos:**
- El filtro activo no se sincroniza. El firmware arranca siempre en MODO_COMP, pero el <select> puede quedar en otro valor tras reconectar. Al abrir el WebSocket, el frontend debería reenviar el filtro elegido, o el firmware debería informar su modo actual.
- El campo f nunca llega. main.js lee d.f y el firmware no lo manda. O lo agregás al paquete o lo sacás del frontend.

**no me interesan:**
- Parseo de comandos con strstr. Funciona hoy, pero es frágil (cualquier cambio de orden o nombre lo rompe). ArduinoJson o un parseo simple de cmd y valor es más seguro.
- La referencia queda obsoleta. Cada vez que el firmware reinicia el filtro (cambio de modo, recalibrar DMP, calibrar mag) el yaw del software salta. El S.ref del frontend sigue apuntando a la referencia vieja. Lo ideal es que el firmware avise con un evento filtro_reiniciado y que la UI limpie o refije la referencia.
- No hay heartbeat. Activá ws.enableHeartbeat(...) en WebSocketsServer para detectar clientes colgados, porque un broadcastTXT hacia un cliente muerto puede demorar el loop.
- No hay reconexión automática en el frontend.
- Si cambia d.t hacia atrás (reinicio del ESP32), S.t0 queda desfasado y el eje X de los gráficos se rompe. Detectá d.t < último t y reiniciá la serie.
- ws:// no funciona si servís la página por HTTPS (contenido mixto). Servila por http:// o abrila como archivo.
- Opcional: pasar a paquetes binarios (32 bytes en vez de ~140) si querés subir la tasa de envío.

---
3. Interfaz

- main.js referencia IDs que no existen en index.html: dR, dP, dY, sR, sP, sY (los valores de roll/pitch/yaw de cada mano) y tiempo. Cada 200 ms, cuando hay datos, $(p+'R').textContent lanza un TypeError en el setInterval. El bloque de Euler numérico nunca se muestra (el de divergencia sí, porque corre antes... en realidad después del forEach, así que tampoco se actualiza). Te falta agregar esos <dd> o la sección "Orientación" en el <aside>.
- El mensaje de error de conexión se pisa. En el handler: ws.onerror manda el texto "No se pudo conectar...", pero inmediatamente onclose dispara 'cerrado' sin mensaje y S.aviso = msg || 'Conexión cerrada.' lo sobrescribe. Solución: en 'cerrado', no pisar el aviso si el estado anterior fue 'error'.
- Código muerto de grabación/exportación. E (estadísticas, filas, t0) nunca se activa porque no hay botones de grabar/exportar ni tiempo en el HTML. Además .rotulo, .izq, .der en el CSS no se usan en el HTML. O restaurás esa funcionalidad (Grabar CSV, con encabezado) o lo borrás.
- borrar conexion.demo().
- renderer.setSize(w, h) sin false deja tamaños en píxeles inline en el canvas, que pelean con el width/height:100% del CSS. Usá renderer.setSize(w, h, false).
- Crear un ShaderMaterial por cada malla de la mano (≈40 por mano) es innecesario: podés compartir uno por mano.

**no me interesan:**
- Falta identificar qué mano es cuál en la escena 3D. Los rótulos (.rotulo) que lo hacían ya no están, y los colores de las manos (azul-verde y violeta-rosa-naranja) no coinciden del todo con los de los gráficos y el chip (--sw es naranja pero la serie de Software es rosa #ff4f9a). Unificá paleta y agregá una leyenda "DMP (izq.) / Software (der.)".
- manos[k].quaternion.slerp(objetivo[k], .4) depende del framerate. Con monitores de 144 Hz suaviza distinto que con 60 Hz. Usá un factor basado en dt (1 - Math.exp(-dt * k)).
- vistaInicial() se llama al cargar: si escena.clientHeight fuera 0 en ese momento, asp da Infinity/NaN y la cámara queda mal. Agregá un guard.
- La referencia (S.ref) arranca en null, así que los primeros datos se ven en crudo hasta que se aprieta "Fijar referencia". Podés fijarla automáticamente con el primer paquete, o tras recalibrar. Además el botón no da ningún feedback visual.
- Los botones de calibración no se deshabilitan mientras se calibra ni se desactivan cuando no hay conexión (ya tenés el estilo button:disabled). La calibración del mag (20 s) merecería una cuenta regresiva.
- #aviso debería ser aria-live="polite" para que los cambios se anuncien.
- Limpieza: borrar el euler viejo comentado en cuat.js, el pausar sin usar en graficos.js, la variable --bad del CSS, y arreglar la indentación de la línea $('estado').textContent en main.js.
- graficos.js usa Chart como global sin declararlo. Funciona con el <script> UMD, pero conviene un comentario o /* global Chart */.
