#import "../../typst/configuracion.typ": informe

#show: informe.with(titulo: "Informe Final")

// Los espacios de cierre se conservan por pedido del grupo.
#let completar(etiqueta) = block(width: 100%, inset: 9pt, stroke: 0.5pt + luma(170))[
  *#etiqueta* #v(0.5cm)
]
#let ficha(archivo, cuerpo) = block(breakable: false)[
  *#archivo* #linebreak() #cuerpo
]
#let tabla(..celdas) = {
  set text(size: 10pt)
  table(columns: (1.25fr, 2.8fr), inset: 6pt, stroke: 0.4pt + luma(170), ..celdas)
}

= Descripción general del proyecto

= Presentación esquemática del proyecto

= Documentación del software del proyecto


#let pend(t) = text(fill: red)[#t]

=== Entorno y bibliotecas

El firmware se compila desde Arduino IDE con el paquete de placas de Espressif. La @tab-entorno indica la configuración con la que se generó y cargó el binario.

#figure(
  {
    set text(size: 10pt)
    table(
      columns: (1.3fr, 2.7fr),
      inset: 5pt,
      stroke: 0.4pt,
      table.header([*Parámetro*], [*Valor*]),
      [Arduino IDE], [2.3.10],
      [Manejador de placas], [`esp32`, de Espressif Systems (instalado desde el Gestor de placas)],
      [Versión del manejador], [3.3.12],
      [Placa seleccionada], [ESP32 Dev Module (`esp32:esp32:esp32`)],
      [Monitor serie], [115200 baudios],
    )
  },
  caption: [Configuración del IDE para compilar y cargar el firmware.],
  kind: table,
) <tab-entorno>



Si el paquete no aparece en el Gestor de placas, hay que agregar la dirección `https://espressif.github.io/arduino-esp32/package_esp32_index.json` en las URLs adicionales de las preferencias del IDE.

La @tab-bibliotecas lista todo lo que el firmware y la interfaz necesitan, y si se pudo usar directamente o hubo que instalarlo.

#figure(
  {
    set text(size: 10pt)
    table(
      columns: (1.45fr, 0.65fr, 1.6fr, 1.9fr),
      inset: 5pt,
      stroke: 0.4pt,
      table.header([*Biblioteca*], [*Versión*], [*Cómo se obtiene*], [*Dónde se usa*]),
      [MPU6050 (Electronic Cats)],
      [1.4.5],
      [*Instalar* en el IDE (Gestor de bibliotecas). Trae I2Cdev, MotionApps20 y helper_3dmath.],
      [`mpu6050.cpp`: DMP, FIFO y calibración],

      [WebSockets (Markus Sattler)],
      [2.7.2],
      [*Instalar* en el IDE (Gestor de bibliotecas).],
      [`wifi_ws.cpp`: servidor WebSocket],

      table.cell(fill: luma(235))[Wire, WiFi, Preferences],
      table.cell(fill: luma(235))[Del manejador],
      table.cell(fill: luma(235))[Uso directo: vienen con el paquete ESP32.],
      table.cell(fill: luma(235))[I²C, Access Point y memoria no volátil (NVS)],

      table.cell(fill: luma(235))[QMC5883L],
      table.cell(fill: luma(235))[—],
      table.cell(fill: luma(235))[Código propio sobre Wire; sin biblioteca externa.],
      table.cell(fill: luma(235))[`qmc5883l.cpp`],

      table.cell(fill: luma(235))[Three.js y OrbitControls],
      table.cell(fill: luma(235))[r186],
      table.cell(fill: luma(235))[Uso directo: archivos en `web/vendor/`.],
      table.cell(fill: luma(235))[Modelos 3D de la interfaz],

      table.cell(fill: luma(235))[Chart.js],
      table.cell(fill: luma(235))[4.6.1],
      table.cell(fill: luma(235))[Uso directo: archivo en `web/vendor/`.],
      table.cell(fill: luma(235))[Gráficos de la interfaz],
    )
  },
  caption: [Bibliotecas del proyecto. Las filas grises no requieren instalación.],
  kind: table,
) <tab-bibliotecas>

Las dos bibliotecas que hay que instalar se entregan junto con el código, en el archivo `firmware/dependencias-arduino.zip`. Se pueden extraer en la carpeta `libraries/` de Arduino o instalar desde el Gestor de bibliotecas con esas mismas versiones. Conviene no tener instaladas otras copias de MPU6050 o I2Cdev, para evitar conflictos de `I2Cdev.h`.

== Access Point y conexión


El ESP32 funciona como Access Point: crea su propia red Wi-Fi y la computadora se conecta a ella, sin router ni Internet. La @fig-red muestra cómo se conectan los equipos y la @tab-ap, los parámetros configurados en el firmware.


#figure(
  {
    set text(size: 9.5pt)
    let caja(titulo, detalle) = box(
      width: 100%,
      inset: 6pt,
      stroke: 0.6pt,
      fill: white,
      align(center)[*#titulo* \ #text(size: 8.5pt)[#detalle]],
    )
    let enlace(etiqueta) = align(center + horizon)[
      #text(size: 8.5pt)[#etiqueta] \
      #sym.arrow.l.r
    ]
    let gris(contenido) = table.cell(fill: luma(235), inset: (x: 7pt, y: 6pt), contenido)
    table(
      columns: (1.55fr, 1.1fr, 1.55fr),
      align: horizon,
      stroke: (x, y) => if x == 1 { none } else {
        (left: 0.6pt, right: 0.6pt, top: if y == 0 { 0.6pt } else { none }, bottom: if y == 3 { 0.6pt } else { none })
      },
      gris[*Computadora*], [], gris[*ESP32*],
      gris(caja([Navegador], [Página web (`http://127.0.0.1:8000`) \ cliente WebSocket])),
      enlace([WebSocket (puerto 81) \ ← muestras \  comandos →]),
      gris(caja([Servidor WebSocket], [Puerto 81])),

      gris(caja([Adaptador Wi-Fi], [Cliente de la red `ManoDMP`])),
      enlace([Wi-Fi 2,4 GHz]),
      gris(caja([Access Point `ManoDMP`], [IP `192.168.4.1`])),

      gris(caja([Puerto USB], [Alimentación y programación])),
      enlace([Cable USB]),
      gris(caja([Puerto USB], [Alimenta la placa])),
    )
  },
  caption: [Conexión entre la computadora y el ESP32. El WebSocket viaja sobre la red Wi-Fi del Access Point; la página se sirve desde la propia computadora.],
  kind: image,
) <fig-red>


#figure(
  {
    set text(size: 10pt)
    table(
      columns: (1.3fr, 2.7fr),
      inset: 5pt,
      stroke: 0.4pt,
      table.header([*Parámetro*], [*Valor*]),
      [Modo Wi-Fi], [Solo Access Point (`WIFI_AP`)],
      [Nombre de la red (SSID)], [`ManoDMP`],
      [Clave], [`mano1234`],
      [IP del ESP32], [`192.168.4.1` (la imprime por el monitor serie al iniciar)],
      [Servidor WebSocket], [Puerto 81],
      [Ahorro de energía del Wi-Fi], [Desactivado, para reducir la latencia],
    )
  },
  caption: [Parámetros del Access Point.],
  kind: table,
) <tab-ap>


La red se crea al encender el ESP32, dentro de `wifiIniciar()`, y el servidor WebSocket queda escuchando en el puerto 81 (@cod-ap).


#figure(
  caption: [Inicio del Access Point y del servidor WebSocket.],
  kind: "codigo",
  [
    ```cpp
    void wifiIniciar() {
      WiFi.mode(WIFI_AP);               // solo Access Point
      WiFi.softAP(AP_SSID, AP_PASS);    // crea la red "ManoDMP"
      WiFi.setSleep(false);             // menor latencia


      ws.begin();                       // servidor WebSocket en el puerto 81
      ws.onEvent(eventoWs);
    }
    ```
  ],
) <cod-ap>


A diferencia del informe de noviembre, el firmware ya no se conecta a una red local ni se anuncia por mDNS: la única forma de acceso es la red `ManoDMP`. Mientras la computadora está conectada a ella no tiene Internet, lo que no afecta al sistema porque la página y sus bibliotecas son locales.

= Documentación relacionada


/* Incluir fotos de las partes físicas construidas del sistema. Incluir capturas de pantalla de la interfaz web que se haya construido. En todos los casos, indicar a qué parte/s corresponden de las que se describen en las secciones anteriores.

Crear un video de no más de 3 minutos con al menos la funcionalidad explicada en la sección anterior. Este video no reemplaza nada de lo anterior ni le agrega información a lo anterior, sino que lo complementa. Incluir en esta sección el enlace al video en algún sistema de almacenamiento de videos (youtube, vimeo, etc.) o archivos (dropbox, Mega, etc.) desde donde se pueda ver y/o descargar, asegurándose que no sea necesario ningún tipo de información o tarea extra como clave, registro (login) en el sistema, etc. Se recomienda que el formato sea .mp4 en el caso de usar almacenamiento de archivos como Dropbox o Mega.

Agregar en esta sección el enlace a la bitácora, donde han documentado los avances/experimentos/etc. de manera cronológica y al sistema de almacenamiento y versionado de código fuente desde donde se pueda obtener todo el código del proyecto.

Agregar en esta sección el enlace al sistema de almacenamiento/repositorio de código utilizado.
*/

== Registro físico del sistema



El prototipo final es una placa perforada con los tres módulos enchufados sobre pines hembra, cosida a una cinta elástica que se ajusta al dorso de la mano. Se alimenta por USB desde la computadora. La @fig-montaje-final muestra el conjunto y la @tab-partes explica qué es cada parte.

#figure(
  grid(
    columns: (1fr, 1fr),
    gutter: 10pt,
    align: horizon,
    image("montaje_final_mano.jpeg", width: 100%, height: 6.6cm, fit: "contain"),
    image("montaje_final_usb.jpg", width: 100%, height: 6.6cm, fit: "contain"),
  ),
  caption: [Montaje final. A la izquierda, colocado en la mano, con el eje Y del MPU6050 hacia los dedos. A la derecha, el conjunto conectado por USB; los números se explican en la @tab-partes.],
) <fig-montaje-final>

#figure(
  {
    set text(size: 10pt)
    table(
      columns: (0.4fr, 1.3fr, 2.8fr, 0.9fr),
      inset: 5pt,
      stroke: 0.4pt,
      table.header([*N.º*], [*Parte*], [*Función en el sistema*], [*Sección*]),
      [1],
      [ESP32],
      [Adquiere los datos, ejecuta los filtros, crea el Access Point y envía las muestras por WebSocket.],
      [3.1 y 3.2],

      [2], [MPU6050], [Acelerómetro, giroscopio y DMP: entrega la orientación de la ruta A.], [3.1],
      [3], [QMC5883L], [Magnetómetro: referencia de rumbo (yaw) para los modos con magnetómetro y Kalman.], [3.1],
      [4],
      [Placa perforada],
      [Soporte de los módulos y conexiones soldadas. Los pines hembra permiten sacar y poner cada módulo.],
      [2.2],

      [5], [Cinta elástica], [Sujeta el conjunto al dorso de la mano. La placa está cosida a ella.], [—],
      [6], [Cable USB], [Alimenta la placa y permite programarla.], [2.2],
    )
  },
  caption: [Partes del montaje y sección donde se describe su funcionamiento.],
  kind: table,
) <tab-partes>

=== Armado completo:

- Soldar tiras de pines hembra en la placa perforada, para el ESP32 y los dos módulos.
- Soldar las conexiones del esquema de la sección 2.2: 3V3, GND, SDA (GPIO21) y SCL (GPIO22) compartidos por los dos sensores, e INT del MPU6050 a GPIO23. XDA y XCL del MPU6050 y DRDY del QMC5883L quedan sin conectar.
- Enchufar el ESP32, el MPU6050 y el QMC5883L en sus pines.
- Coser la placa a la cinta elástica.
- Colocar la cinta en la mano con el eje Y del MPU6050 hacia los dedos y conectar el cable USB.


La @fig-capas muestra cómo se apilan las partes. Los módulos no están soldados a la placa, sino enchufados, por lo que cualquiera puede reemplazarse sin desarmar el resto.

#figure(
  {
    set text(size: 9.5pt)
    let capa(relleno: white, cuerpo) = block(
      width: 100%,
      inset: 6pt,
      stroke: 0.6pt,
      fill: relleno,
      align(center, cuerpo),
    )
    align(center, block(width: 9.5cm, {
      align(center)[#text(size: 8.5pt)[Cable USB hacia la computadora (alimentación y programación) \ #sym.arrow.b]]
      v(2pt)
      stack(
        spacing: 3pt,
        grid(
          columns: (1.5fr, 1fr, 1fr),
          column-gutter: 3pt,
          capa[*ESP32*], capa[*MPU6050*], capa[*QMC5883L*],
        ),
        capa(relleno: luma(230))[Pines hembra],
        capa(relleno: luma(205))[Placa perforada con las conexiones soldadas],
        capa(relleno: luma(160))[Cinta elástica],
        capa(relleno: luma(240))[Dorso de la mano],
      )
    }))
  },
  caption: [Montaje completo.],
  kind: image,
) <fig-capas>

El conjunto se coloca con el eje Y del MPU6050 apuntando hacia los dedos. El modelo 3D de la interfaz supone esa orientación; con otra, los movimientos se ven girados.

El sistema se alimenta por el cable USB de la computadora. También se probó con una batería LiPo de 3,7 V, pero para la presentación se descartó para no sumar una fuente de error ajena a lo que se quiere mostrar.



== Interfaz de visualización



La @fig-interfazz muestra la interfaz web y la @tab-interfazz explica cada una de sus partes. Es la aplicación descripta en la sección 3.4: se abre desde la computadora y se conecta al ESP32 por WebSocket.

#figure(
  image("interfaz_final.jpg", width: 100%),
  caption: [Interfaz web de visualización. Los números se explican en la @tab-interfazz.],
) <fig-interfazz>

#figure(
  {
    set text(size: 10pt)
    table(
      columns: (0.4fr, 1.3fr, 2.8fr, 0.9fr),
      inset: 5pt,
      stroke: 0.4pt,
      table.header([*N.º*], [*Parte*], [*Función*], [*Sección*]),
      [1],
      [Visor 3D],
      [Dos manos con sus ejes: la verde muestra la orientación del DMP y la rosa, la del filtro por software.],
      [3.4],

      [2], [Conexión], [Dirección del ESP32 (`ws://192.168.4.1:81`) y botones para conectar y desconectar.], [3.2],
      [3],
      [Datos],
      [Divergencia entre las dos estimaciones, frecuencia real, muestras recibidas y paquetes perdidos.],
      [3.4],

      [4], [Filtro], [Selector del filtro del software: complementario con o sin magnetómetro, o Kalman.], [3.1],
      [5], [Calibración], [Fijar referencia, calibrar el DMP y calibrar el magnetómetro.], [3.1],
      [6], [Gráficos], [Roll, pitch y yaw en el tiempo, para el DMP y para el software.], [3.4],
    )
  },
  caption: [Partes de la interfaz y sección donde se describen.],
  kind: table,
) <tab-interfazz>


== Video, bitácora y código fuente

El video muestra el caso de uso de la sección 3.5.3 con el prototipo físico y la interfaz.

#completar([Enlace al video de demostración:])

- Repositorio del proyecto: #link("https://github.com/tpII/2026-a5-mano-simulada-dmp")[github.com/tpII/2026-a5-mano-simulada-dmp]
- Bitácora: #link("https://github.com/tpII/2026-a5-mano-simulada-dmp/wiki/BITACORA")[github.com/tpII/2026-a5-mano-simulada-dmp/wiki/BITACORA]


#pagebreak()
#counter(heading).update(0)
#set heading(numbering: "A.1.")
= Materiales y presupuesto  /*TODO: agregar guante*/

