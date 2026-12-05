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

/*Enfocar la descripción mayormente en términos de objetivos/funcionalidad. Identificar a) qué fue propuesto originalmente, b) qué fue propuesto/modificado a partir de las evaluaciones de la cátedra y c) qué fue determinado por otras decisiones de desarrollo hasta completar el proyecto tal como se entrega. No detallar lo que luego estará en secciones subsiguientes de este informe, sino dejar las indicaciones correspondientes en esta sección para ser luego explicadas en el resto del informe.*/



El proyecto tiene como objetivo comparar dos estrategias de estimación de orientación tridimensional: la orientación calculada por el procesador digital de movimiento (DMP) de un sensor inercial y una segunda estimación obtenida mediante filtros ejecutados en un ESP32. Para esto se desarrolló un sistema de adquisición, procesamiento y visualización que permite observar simultáneamente ambas orientaciones sobre dos modelos de una mano y comparar su evolución mediante gráficos.

La propuesta surgió del estudio de la deriva del giroscopio y de las posibilidades de reducirla mediante la combinación de sensores. En el Plan de Proyecto se propuso utilizar un MPU9250, que reúne acelerómetro, giroscopio y magnetómetro, montado sobre un guante y conectado por I²C a un ESP32. Se plantearon dos métodos de filtrado por software, complementario y Kalman, una conexión inalámbrica con la computadora y una frecuencia objetivo de 50 Hz.

Durante las primeras pruebas se utilizó un MPU6050 y un magnetómetro QMC5883L. Posteriormente, ante las dificultades para poner en funcionamiento las dos unidades del MPU9250 disponibles, se decidió mantener esos sensores como componentes definitivos. El cambio conservó la posibilidad de comparar la estimación de seis ejes del DMP con filtros que incorporan una referencia magnética para el rumbo. Esta modificación ya estaba incorporada en el informe de noviembre.

En relación con las especificaciones de la cátedra, la versión documentada configura el ESP32 como Access Point y permite utilizar el sistema sin un router ni una conexión a Internet. La aplicación web se ejecuta en la computadora y establece una conexión WebSocket con la placa. Los esquemas de procesos y conexiones, junto con el alcance de los requerimientos, se presentan en la sección 2.

Como decisiones de desarrollo, se incorporaron tres modos seleccionables: complementario sin magnetómetro, complementario con magnetómetro y Kalman. El filtro complementario pasó de una integración por ángulos independientes a una implementación en cuaterniones con realimentación proporcional e integral. Además, se agregó el almacenamiento de la calibración magnética en la memoria no volátil del ESP32. El funcionamiento de los filtros y la organización de los archivos se explican en la sección 3.

La mano virtual representa la orientación del conjunto de sensores. El sistema no mide la posición de la mano en el espacio ni la flexión individual de los dedos. La comparación entre estimaciones permite estudiar diferencias de comportamiento, pero no proporciona por sí sola una medida de exactitud: el DMP también presenta limitaciones y no constituye una referencia externa de orientación conocida.

= Presentación esquemática del proyecto


/*Actualización completa de proyecto tal como se entrega, en dos esquemas gráficos:
1.- Gráfico de procesos y funciones del proyecto, identificando cuáles fueron implementadas por el grupo de desarrollo y cuáles son utilizadas de otras fuentes. Consultar con cada docente el nivel de detalle requerido. Dependiendo del docente y del proyecto en particular, pueden requerirse gráficos de casos de uso relacionándolo con el gráfico de procesos y funciones del proyecto. 
2.- Esquemático de conexiones del hardware utilizado para construir el sistema. Todos los módulos/”breakouts” utilizados deben identificarse de manera explícita en el gráfico.
Identificar qué funcionalidades y requerimientos de los enumerados en informes anteriores pueden demostrarse cumplidos, cuáles de manera parcial y cuáles se agregaron si ese fuera el caso. */



== Procesos, funciones y origen de los componentes

El sistema se organiza en tres etapas: adquisición de las mediciones, estimación de orientación y visualización. La @fig-procesos muestra el recorrido de los datos y diferencia los desarrollos del grupo de los componentes de terceros.

#figure(
  {
    set text(size: 10pt)
    let caja(titulo, cuerpo, externo: false) = block(width: 100%, inset: 8pt, stroke: 0.6pt, fill: if externo {
      luma(235)
    } else { white })[
      #align(center)[*#titulo* \ #cuerpo]
    ]
    stack(
      dir: ttb,
      spacing: 5pt,
      caja(
        [Sensores sobre el soporte de la mano],
        [MPU6050: acelerómetro, giroscopio y DMP. QMC5883L: campo magnético.],
        externo: true,
      ),
      align(center)[↓ I²C a 400 kHz e interrupción del MPU6050],
      grid(
        columns: (1fr, 1fr),
        gutter: 8pt,
        caja(
          [Ruta A · DMP],
          [Firmware MotionApps e I2Cdevlib: inicialización y extracción del cuaternión.],
          externo: true,
        ),
        caja(
          [Ruta B · ESP32],
          [Lectura, conversión de unidades y calibración. Complementario con/sin magnetómetro o Kalman.],
        ),
      ),
      align(center)[↓ Dos cuaterniones, contador y tiempo],
      caja(
        [Comunicación implementada por el grupo],
        [Preparación de JSON y comandos. Access Point mediante WiFi; servidor mediante WebSockets.],
      ),
      align(center)[↓ Wi-Fi / WebSocket · puerto 81],
      caja(
        [Aplicación web implementada por el grupo],
        [Recepción, referencia de yaw, modelos de mano, gráficos y diagnóstico de recepción. Renderizado: Three.js. Gráficos: Chart.js.],
      ),
      align(center)[↑ Selección de filtro y solicitudes de calibración],
    )
  },
  caption: [Procesos y funciones. Los bloques grises identifican sensores y procesamiento/bibliotecas de terceros; los blancos describen la integración desarrollada por el grupo.],
) <fig-procesos>

El DMP calcula su orientación dentro del MPU6050. El ESP32 extrae el cuaternión correspondiente y, por otra ruta, calcula la orientación por software a partir de las mediciones de los sensores. La ruta de software no utiliza el cuaternión del DMP para estimar la orientación. Ambas rutas comparten el acelerómetro y el giroscopio, por lo que tampoco son mediciones independientes del movimiento.

El firmware atiende las interrupciones del DMP y calcula el intervalo de integración con tiempos tomados en la rutina de interrupción. Se procesa el paquete disponible más reciente y se transmite cuando el contador de interrupciones es múltiplo de dos. Con la salida nominal de aproximadamente 100 Hz de MotionApps, esto corresponde a una transmisión objetivo de 50 Hz. La frecuencia efectiva depende de la atención del bucle, la FIFO y la comunicación, y se observa desde la interfaz.

== Conexiones del hardware

Los módulos utilizados son una placa de desarrollo ESP32-WROOM-32, un módulo con MPU6050 y un módulo con QMC5883L. Ambos sensores comparten el bus I²C y se alimentan desde la salida de 3,3 V de la placa. El esquema de la @fig-conexiones se corresponde con los pines definidos en el firmware.

#figure(
  image("esquema-conexiones.svg", width: 100%),
  caption: [Esquemático de conexiones entre los tres módulos. Las uniones indican derivaciones del mismo conductor. El USB alimenta y programa la placa de desarrollo.],
) <fig-conexiones>

#figure(
  {
    set text(size: 10pt)
    table(
      columns: (1fr, 1fr, 1fr, 1.7fr),
      inset: 5pt,
      stroke: 0.4pt,
      table.header([*ESP32*], [*MPU6050*], [*QMC5883L*], [*Función*]),
      [3V3], [VCC], [VCC], [Alimentación de sensores],
      [GND], [GND], [GND], [Masa común],
      [GPIO21], [SDA], [SDA], [Datos I²C],
      [GPIO22], [SCL], [SCL], [Reloj I²C],
      [GPIO23], [INT], [Sin conexión], [Aviso de paquete del DMP],
    )
  },
  caption: [Asignación de pines del prototipo.],
  kind: table,
)

El MPU6050 responde en la dirección `0x68`, con AD0 en nivel bajo mediante la configuración del módulo utilizado. El QMC5883L responde en `0x0D`. Los pines auxiliares XDA y XCL del MPU6050 y DRDY del magnetómetro no se utilizan. El firmware consulta el magnetómetro desde el ciclo de adquisición; no emplea una segunda interrupción para este sensor.

Para reconstruir el montaje deben conservarse la posición relativa y la orientación de ambos sensores. El código utiliza los componentes X, Y y Z del magnetómetro sin una matriz adicional de alineación, por lo que cambiar físicamente la orientación de un módulo respecto del otro exige revisar esa correspondencia. La placa perforada y las tiras de pines funcionan como soporte y conexión de los módulos; no reemplazan sus circuitos de alimentación.

== Cumplimiento de los requerimientos

La @tab-requerimientos relaciona los objetivos de las entregas anteriores con la implementación disponible. Se diferencia la presencia de una función en el código de su validación experimental completa.

#figure(
  {
    set text(size: 9.5pt)
    table(
      columns: (1.65fr, 0.85fr, 2.7fr),
      inset: 5pt,
      stroke: 0.4pt,
      table.header([*Requerimiento*], [*Estado*], [*Alcance de la entrega*]),
      [Adquirir aceleración, giro y campo magnético],
      [Cumplido con modificación],
      [MPU6050 y QMC5883L por I²C en reemplazo del MPU9250.],

      [Obtener orientación del DMP], [Implementado], [MotionApps de seis ejes; no incorpora el magnetómetro.],
      [Estimar orientación por software],
      [Implementado],
      [Complementario en cuaterniones y Kalman por ángulos, ejecutados en el ESP32.],

      [Seleccionar al menos dos métodos], [Implementado], [Tres modos: complementario sin/con magnetómetro y Kalman.],
      [Transmitir por red],
      [Implementado],
      [Access Point y WebSocket bidireccional; no requiere infraestructura externa.],

      [Visualizar ambas orientaciones],
      [Implementado],
      [Dos modelos 3D y tres gráficos superpuestos de roll, pitch y yaw.],

      [Adquisición y transmisión a 50 Hz],
      [Parcial],
      [Procesamiento asociado al DMP y envío nominal a 50 Hz. Falta registrar una medición sostenida del sistema final.],

      [Comparar deriva y vibración],
      [Parcial],
      [Herramientas de comparación disponibles; no se dispone de una serie final de ensayos que permita jerarquizar los filtros.],

      [Montaje sobre un guante],
      [Por documentar],
      [Se conservan imágenes del montaje preliminar. Se reserva espacio para fotografías del dispositivo terminado.],

      [Calibración desde la interfaz],
      [Agregado; parcial],
      [Comandos implementados. El firmware no informa por WebSocket la finalización de las calibraciones.],

      [Persistencia de calibración magnética],
      [Agregado],
      [Offsets y escalas almacenados en NVS y recuperados al iniciar.],

      [Diagnóstico de recepción],
      [Agregado],
      [Frecuencia, muestras y estimación de omisiones mediante contador y divisor de envío.],
    )
  },
  caption: [Estado de las funciones y requerimientos del proyecto.],
  kind: table,
) <tab-requerimientos>

Los controles de conexión y desconexión actúan sobre el cliente web; no detienen la adquisición del ESP32. La variable de transmisión presente en el firmware no se utiliza para pausar el envío. Tampoco se ofrece un control operativo para grabar o exportar ensayos, aunque se conserva parte de esa lógica en JavaScript.

= Documentación del software del proyecto


/*Se debe indicar para cada carpeta y archivo su contenido y explicación de lo implementado y/o configurado en el mismo, no incluir código fuente en este informe a menos que se considere estrictamente necesario (corroborar con el docente a cargo). Se sugiere incluir en el código los comentarios necesarios para asociar la descripción hecha en esta sección en el código fuente propiamente dicho. En el caso de archivos de código fuente (.c, .cpp, .py, etc.), se deben listar las funciones y el objetivo de cada una de ellas.

En general, para todos los proyectos debe haber una descripción de cómo replicarlo, debe quedar claro cómo (re)construir el proyecto completo, además de la instalación del software.

Para los proyectos desarrollados con hardware Arduino-NodeMCU-ESP8266-ESP32:
- Identificar la instalación de manejadores de placa/s instaladas en el IDE de Arduino.
- Identificar la versión de manejador de placa utilizada en el IDE de Arduino y la configuración de nombre de placa con la cual se genera y carga el binario en la placa desde el IDE de Arduino. 
- Identificar todas las bibliotecas/librerías que tuvieron que ser instaladas, que deben ser entregadas junto con el código fuente, dado que en un paso posterior otro grupo deberá reconstruir el proyecto para su continuación/mejora/etc. Además, aclarar si se pudieron utilizar de manera directa como parte del proyecto o tuvieron que ser instaladas en el IDE de Arduino. 

Detallar al menos un caso de uso o un diagrama de secuencia utilizando como punto de partida una función del proyecto de las que se describieron en la Sección 2, de manera tal que se pueda asociar la funcionalidad del proyecto con el software y hardware involucrados. En caso de duda, consultar y acordar con el docente a cargo del proyecto.*/


== Adquisición y estimación de orientación

=== Inicialización y lectura de los sensores

Al encender el sistema se inicia el puerto serie a 115200 baudios y el bus I²C a 400 kHz, se configura el QMC5883L y se recupera su calibración, si existe. Luego se inicializa el MPU6050, se carga el firmware del DMP y se calibran acelerómetro y giroscopio. Durante esta etapa el conjunto debe permanecer inmóvil. Finalmente se habilitan el DMP, su interrupción y la comunicación inalámbrica.

La rutina de interrupción registra el tiempo con `micros()`, incrementa el contador de eventos y activa una bandera. La lectura y el procesamiento se realizan después, desde `loop()`, para mantener breve la interrupción. Se extrae el cuaternión del paquete de la FIFO y se leen los registros de aceleración y velocidad angular con `getMotion6()`. Estas mediciones no proceden del mismo paquete FIFO y pueden presentar un pequeño desfase temporal respecto del cuaternión del DMP.

La aceleración se convierte a unidades de gravedad y la velocidad angular a radianes por segundo. Los factores de conversión se calculan a partir de los rangos configurados en el sensor. El intervalo entre interrupciones consecutivas determina el paso de integración. Se descartan intervalos no positivos o superiores a 0,1 s. La primera muestra válida inicializa los filtros y no se transmite como una actualización de orientación.

El magnetómetro se consulta al iniciar los filtros, cuando está activo un modo que lo necesita o mientras se calibra. Las lecturas se mantienen en cuentas del conversor y se corrigen por eje. Para obtener el rumbo interesa la dirección del vector magnético, por lo que no se realiza una conversión a unidades de campo.

=== Filtro complementario

La versión final utiliza un filtro complementario no lineal en cuaterniones con corrección proporcional e integral. Este reemplaza la integración independiente de roll, pitch y yaw utilizada durante las primeras pruebas. El estado contiene un cuaternión normalizado y tres acumuladores de error.

En cada actualización se calcula la diferencia entre la dirección de gravedad estimada y la medida por el acelerómetro. Para reducir la influencia de aceleraciones producidas por el movimiento, esta corrección solo se aplica si la magnitud de la aceleración se encuentra entre 0,7 g y 1,3 g. El error corrige la velocidad angular antes de integrar el cuaternión. Las ganancias fijadas en el código son $K_P = 2,0$ y $K_I = 0,05$.

En el modo sin magnetómetro la inclinación se corrige con la gravedad, pero el yaw no tiene una referencia absoluta. En el modo con magnetómetro se agrega la corrección de dirección del campo magnético. Esta referencia permite corregir la deriva del rumbo, aunque su utilidad depende de la calibración, la orientación relativa de los sensores y las perturbaciones del entorno. Solo se actualiza el modo seleccionado; al cambiarlo se reinicia la estimación con las mediciones disponibles.

=== Filtro de Kalman

La implementación utiliza tres filtros de Kalman de un eje, uno para cada ángulo. Cada uno estima el ángulo y un sesgo de velocidad angular, y mantiene una matriz de covarianza de 2 por 2. La predicción integra la velocidad angular corregida por el sesgo; la corrección combina esa predicción con un ángulo de referencia.

Antes de predecir, las velocidades del giroscopio se transforman en velocidades de Euler según la inclinación estimada. Roll y pitch se corrigen con el acelerómetro cuando su magnitud está entre 0,75 g y 1,25 g. El yaw se corrige con el rumbo magnético compensado por inclinación cuando el vector magnético tiene magnitud distinta de cero. Las diferencias circulares de roll y yaw se normalizan para evitar saltos artificiales al cruzar ±180°.

Los parámetros actuales son `Q_angle = 3e-7`, `Q_gyro = 9e-7` y `R_measure = 9e-6`; los mismos valores se utilizan en los tres ejes. Se limita el pitch estimado a ±1,47 rad y se acota el divisor asociado al coseno de pitch. Estas medidas evitan divisiones próximas a cero, pero también restringen el comportamiento cerca de las singularidades de Euler. Por esto, la existencia de tres filtros no implica que se haya resuelto la estimación de cualquier orientación sin limitaciones. La salida se convierte a cuaternión antes de enviarse.

=== Calibración del magnetómetro

La calibración se inicia desde la interfaz y acumula mínimos y máximos de cada eje durante 20 segundos de lecturas válidas. El usuario debe girar el dispositivo lentamente en todas las direcciones y alejarlo de imanes u objetos que alteren el campo. El offset de cada eje es el punto medio entre sus extremos. La escala iguala su semiamplitud con el promedio de las tres semiamplitudes.

El procedimiento corrige el desplazamiento del centro de las mediciones y una diferencia de escala entre ejes. Se trata de una compensación simplificada: no ajusta un elipsoide completo ni corrige una desalineación entre módulos. Si alguna semiamplitud es menor a 300 cuentas se rechaza el resultado y se conserva la calibración anterior. Si se acepta, se guardan offsets y escalas en NVS mediante `Preferences`, dentro del espacio `mag_cal`, y se solicita reiniciar los filtros.

A diferencia de la versión de noviembre, los parámetros no deben obtenerse en cada encendido: se recuperan de la memoria no volátil. Sin embargo, corresponde repetir la calibración si cambia el montaje o el entorno magnético. Durante la calibración no se actualiza el vector corregido utilizado por los filtros. El cierre de los 20 segundos se comprueba al recibir lecturas; un fallo persistente de I²C puede impedir que la calibración finalice.

== Comunicación e interpretación de la comparación

El ESP32 crea la red `ManoDMP`, con clave `mano1234`, y ejecuta el servidor WebSocket en el puerto 81. La interfaz propone la dirección `ws://192.168.4.1:81`. La IP efectiva se imprime por serie. La versión actual utiliza exclusivamente `WIFI_AP`; la conexión adicional a un router y el anuncio mDNS descriptos durante el desarrollo no forman parte de este firmware.

Cada mensaje contiene los campos que se detallan en la @tab-mensajes. Los cuaterniones se transmiten con cuatro decimales y en orden escalar primero. La interfaz los normaliza antes de utilizarlos.

#figure(
  tabla(
    table.header([*Campo*], [*Significado*]),
    [`n`],
    [Contador de interrupciones del DMP asociado a la muestra.],
    [`k`],
    [Divisor de transmisión; actualmente vale 2.],
    [`t`],
    [Tiempo del ESP32 al preparar el mensaje, en milisegundos.],
    [`f`],
    [Modo activo: `comp`, `mag` o `kalman`.],
    [`dmp`],
    [Cuaternión del DMP: cuatro componentes en orden w, x, y, z.],
    [`sw`],
    [Cuaternión estimado por el filtro de software activo, en el mismo orden.],
  ),
  caption: [Contenido de cada muestra transmitida.],
  kind: table,
) <tab-mensajes>

La interfaz envía los comandos `filtro`, con el valor del modo seleccionado, `calibrar` y `calibrarMag`. Al abrir la conexión vuelve a enviar el filtro elegido para sincronizarlo con el firmware. La solicitud de recalibración del MPU6050 activa una bandera y se ejecuta desde el bucle principal; aun así, la rutina de calibración es bloqueante e interrumpe temporalmente la atención de la red y el envío de muestras.

El contador permite estimar omisiones respecto del paso de envío esperado. El indicador denominado “Paquetes perdidos” no mide pérdidas de datagramas de red: WebSocket utiliza TCP. Los saltos pueden reflejar paquetes de adquisición no atendidos o muestras descartadas antes de transmitir, y la estimación depende de que el divisor y la sesión se mantengan coherentes.

La escena muestra el DMP a la izquierda y el filtro de software a la derecha. En el modelo, X apunta hacia el meñique, Y hacia los dedos y Z sale del dorso. El cuaternión se aplica al modelo reordenando sus componentes al formato de Three.js. Para los gráficos, `euler()` realiza una conversión adaptada a los ejes de la mano; sus rótulos deben interpretarse según esa convención de visualización.

“Fijar referencia” guarda el yaw de cada estimación por separado y aplica su inversa a las lecturas siguientes. Esta operación alinea el rumbo inicial de las dos manos, conservando su inclinación. Por lo tanto, la comparación posterior muestra la evolución relativa a esas referencias y no la diferencia de rumbo absoluto que existía al fijarlas.

La divergencia angular se calcula como el menor ángulo entre los cuaterniones normalizados:

$ theta = 2 arccos(min(1, abs(q_"DMP" dot q_"SW"))) $.

El valor se convierte a grados. La métrica es independiente del signo elegido para representar un cuaternión, pero depende de las referencias aplicadas. Además, una divergencia pequeña no demuestra que ambas estimaciones coincidan con la orientación real.

== Organización y funciones del firmware

La carpeta `firmware/` contiene el programa que se compila y carga en el ESP32. Sus archivos se organizan por responsabilidad. Los encabezados asociados declaran los tipos, variables compartidas y funciones que utiliza cada módulo.

#ficha([`firmware.ino`], [
  `setup()` configura serie, I²C, sensores, calibración inicial y red. `loop()` atiende el WebSocket, ejecuta solicitudes pendientes y procesa los paquetes disponibles. `procesarPaquete()` convierte unidades, consulta el magnetómetro, determina el intervalo, inicializa o actualiza el filtro y decide el envío.
])

#ficha([`src/config.h` y `src/tipos.h`], [
  El primero concentra pines, dirección del magnetómetro, credenciales del Access Point, puerto WebSocket, divisor de envío y declaraciones del estado compartido. El segundo define `Vec3` y los modos `MODO_COMP`, `MODO_MAG` y `MODO_KALMAN`. No contienen funciones.
])

#ficha([`src/sensores/mpu6050.cpp` y `mpu6050.h`], [
  `isrDmp()` registra tiempo, contador y aviso de paquete dentro de una sección crítica. `mpuIniciar()` verifica la conexión, inicializa el DMP, calibra, habilita la interrupción y obtiene los factores de conversión. `mpuRecalibrar()` detiene el DMP, repite la calibración, limpia la FIFO y reinicia el filtro. `mpuLeerPaquete()` recupera el tiempo y contador, extrae el cuaternión y lee aceleración y giro. El encabezado publica las funciones y el estado de adquisición.
])

#ficha([`src/sensores/qmc5883l.cpp` y `qmc5883l.h`], [
  `magIniciar()` configura el período de set/reset y el modo de medida por I²C. `magLeer()` lee seis bytes, reconstruye los tres enteros, acumula datos si se está calibrando o aplica offset y escala. `yawDesdeMag()` proyecta el campo según roll y pitch y calcula el rumbo con compensación de inclinación. El encabezado expone estas funciones y el vector magnético.
])

#ficha([`src/calibracion/calibracion_mag.cpp` y `calibracion_mag.h`], [
  `magComenzarCalibracion()` reinicia extremos y tiempo; `magActualizarCalibracion()` acumula mínimos/máximos y comprueba el plazo; `magFinalizarCalibracion()` valida amplitudes, calcula parámetros y reinicia el filtro si el resultado es aceptado. `magGuardarCalibracion()` almacena los parámetros en NVS y `magCargarCalibracion()` recupera un conjunto válido. El encabezado declara las funciones, offsets, escalas y bandera de calibración.
])

#ficha([`src/filtros/filtros.cpp` y `filtros.h`], [
  `filtroIniciar()` obtiene la inclinación inicial con el acelerómetro y el rumbo magnético, e inicializa las tres alternativas. `filtroActualizar()` actualiza únicamente el modo activo. `filtroCambiarModo()` registra una nueva selección y solicita reinicializar. `elegirCuaternionSoftware()` copia o construye el cuaternión del modo seleccionado para transmitirlo. El encabezado declara la interfaz común de filtrado.
])

#ficha([`src/filtros/complementario.cpp` y `complementario.h`], [
  `complementarioIniciar()` construye el cuaternión inicial y pone en cero el error acumulado. `complementarioActualizar()` calcula correcciones con gravedad y, opcionalmente, magnetismo; realimenta la velocidad, integra y normaliza. El encabezado define `Complementario`, con su cuaternión y acumuladores, y declara ambas funciones.
])

#ficha([`src/filtros/kalman.cpp` y `kalman.h`], [
  `kalman1dIniciar()` configura estado, covarianza y ruido de un eje; `kalman1dPredecir()` propaga ángulo y covarianza; `kalman1dCorregir()` calcula ganancia, innovación, estado y covarianza corregidos. `kalmanIniciar()` inicializa los tres ejes; `kalmanActualizar()` transforma velocidades, predice y aplica las referencias disponibles; `kalmanCuaternion()` convierte los ángulos estimados. El encabezado define `Kalman1D` y declara estas seis funciones.
])

#ficha([`src/matematica/matematica.cpp` y `matematica.h`], [
  `normalizarAngulo()` lleva un ángulo a ±π; `cuatDesdeEuler()` convierte roll, pitch y yaw a un cuaternión; `normalizarCuat()` ajusta su norma a uno si es distinta de cero. El encabezado declara estas operaciones compartidas.
])

#ficha([`src/comunicacion/wifi_ws.cpp` y `wifi_ws.h`], [
  `wifiIniciar()` crea el Access Point y configura el servidor; `wsLoop()` atiende sus eventos; `eventoWs()` informa conexiones/desconexiones por serie y deriva mensajes de texto; `manejarComando()` interpreta el modo o la calibración solicitada. `nombreModo()` traduce el modo a texto; `enviarMuestra()` prepara el JSON y lo distribuye si hay clientes; `enviarError()` comunica un error. El encabezado declara las cuatro funciones públicas: inicio, atención, muestras y errores.
])

== Organización y funciones de la aplicación web

La carpeta `web/` contiene una aplicación estática. No requiere una etapa de construcción ni un gestor de paquetes. Las bibliotecas se incluyen localmente para que la visualización no dependa de Internet.

#ficha([`index.html`, `favicon.ico` y `estilos/estilo.css`], [
  El HTML define la escena, los tres gráficos y los controles de conexión, selección y calibración. Declara el mapa de importación de Three.js y carga Chart.js. El icono identifica la página. La hoja de estilos organiza el panel, los estados y las adaptaciones a pantallas angostas. No contienen funciones propias de adquisición o filtrado.
])

#ficha([`js/main.js`], [
  Integra escena, conexión, gráficos y controles. `crearRef()` obtiene la referencia de yaw; `$()` busca elementos del documento y `f1()` da formato a ángulos; `etiqueta()` crea rótulos de ejes; `ejesCuerpo()` construye las guías de cada mano; `vistaInicial()` restablece cámara; `sensorAThree()` reordena el cuaternión; `onDato()` procesa recepción, referencia, modelos, ángulos y divergencia; `reiniciarSerie()` limpia contadores y gráficos. Los manejadores de botones envían comandos o ajustan la vista. Un observador adapta el lienzo, el bucle de animación interpola las orientaciones y dos temporizadores actualizan gráficos e indicadores. Se conserva un estado de grabación sin controles que lo activen.
])

#ficha([`js/conexion.js`], [
  `crearConexion()` construye la interfaz de comunicación. Su función interna `cerrar()` libera la conexión o simulación anterior. Los métodos `ws()`, `detener()`, `enviar()` y `filtro()` abren/cerran WebSocket, envían JSON y conservan la selección. `demo()` genera orientaciones sintéticas para pruebas y no está expuesto como control de la página. Los eventos de WebSocket notifican estado, interpretan JSON y entregan las muestras a `onDato()`.
])

#ficha([`js/cuat.js`], [
  `mul()` multiplica cuaterniones; `conj()` obtiene el conjugado; `norm()` normaliza; `angulo()` calcula la separación angular; `euler()` obtiene los ángulos según los ejes de visualización; `desdeEuler()` construye un cuaternión desde grados y es utilizado por la simulación; `getYaw()` extrae la rotación de rumbo empleada como referencia.
])

#ficha([`js/graficos.js`], [
  `crearGraficos()` configura los tres gráficos de Chart.js; la función interna `serie()` define la apariencia de cada curva. La interfaz devuelta contiene `push()` para agregar ángulos y tiempo, `dibujar()` para refrescar, `limpiar()` para vaciar y `pausar()` para controlar el refresco. Se conservan hasta 400 muestras, aproximadamente ocho segundos a 50 Hz. Se interrumpe el trazo ante saltos mayores a 180°.
])

#ficha([`js/mano.js`], [
  Define paletas y programas de sombreado. `material()` construye el material visual; `cajaRedonda()` genera la geometría de la palma; `crearMano()` organiza palma, dedos, pulgar y articulaciones en un grupo. Su función local `add()` agrega cada malla. Los programas GLSL `main()` calculan la apariencia del material en los vértices y fragmentos. La flexión de los dedos queda fijada por el modelo y no proviene de sensores.
])

#ficha([`vendor/` y `README.md`], [
  `three.module.js` y `three.core.js` contienen Three.js revisión 186; `OrbitControls.js` agrega el control de cámara; `chart.umd.min.js` contiene Chart.js 4.6.1. Son dependencias de terceros y sus funciones internas no fueron implementadas por el grupo. El README indica cómo iniciar el servidor local.
])

== Reconstrucción y puesta en funcionamiento

=== Entorno y bibliotecas

El firmware se desarrolla para Arduino sobre ESP32. En el IDE debe instalarse el paquete *esp32 de Espressif Systems* desde el Gestor de placas y seleccionarse *ESP32 Dev Module*, cuyo identificador es `esp32:esp32:esp32`. Ese identificador aparece en la configuración local del monitor serie utilizada durante el desarrollo.

#completar([Versión del paquete ESP32 utilizada por el grupo:])

Se verificó la compilación del firmware con el paquete de Espressif 3.3.12 y la placa ESP32 Dev Module, utilizando las bibliotecas indicadas a continuación. El resultado ocupó 959.171 bytes de programa y 50.624 bytes de variables globales. Esta comprobación valida la construcción en el entorno disponible al redactar el informe; no reemplaza el registro de la versión utilizada en los ensayos ni una prueba sobre el dispositivo físico. El monitor serie se configura a 115200 baudios. No se requiere modificar la frecuencia de CPU para alcanzar los 50 Hz de transmisión: se trata de magnitudes diferentes.

#figure(
  {
    set text(size: 10pt)
    table(
      columns: (1.5fr, 0.7fr, 2.7fr),
      inset: 5pt,
      stroke: 0.4pt,
      table.header([*Dependencia*], [*Versión*], [*Instalación y uso*]),
      [MPU6050, Electronic Cats],
      [1.4.5],
      [Biblioteca externa instalada en Arduino. Incluye I2Cdev, MotionApps20 y helper_3dmath.],

      [WebSockets, Markus Sattler], [2.7.2], [Biblioteca externa instalada en Arduino. Aporta WebSocketsServer.],
      [Arduino, Wire, WiFi y Preferences],
      [Según paquete ESP32],
      [Incluidas con el manejador de placa; no se instalan por separado.],

      [Three.js y OrbitControls], [r186], [Archivos locales de `web/vendor/`, utilizados directamente.],
      [Chart.js], [4.6.1], [Archivo local de `web/vendor/`, utilizado directamente.],
    )
  },
  caption: [Dependencias identificadas en los archivos disponibles.],
  kind: table,
)

Se adjunta `dependencias-arduino.zip`, con las copias locales completas de MPU6050 1.4.5 y WebSockets 2.7.2. Para reconstruir el entorno pueden extraerse las dos carpetas dentro de `libraries/` del directorio de proyectos de Arduino, o instalarse esas versiones desde el Gestor de bibliotecas. No deben mantenerse copias duplicadas de distintas versiones. La distribución de MPU6050 utilizada ya incluye `I2Cdev.h`; no requiere agregar otra copia independiente de I2Cdevlib.

El QMC5883L se configura mediante Wire con código propio y no necesita una biblioteca externa específica. Las bibliotecas Adafruit empleadas en pruebas iniciales no son necesarias para compilar el firmware final.

=== Armado, carga y apertura de la interfaz

+ Obtener el repositorio completo, incluidos `firmware/`, `web/` y las dependencias entregadas. Para reproducir una entrega específica conviene conservar también el identificador de revisión del código.
+ Con la alimentación desconectada, conectar los módulos según la figura de conexiones. Mantener ambos sensores sujetos al mismo soporte y conservar su orientación relativa.
+ Instalar Arduino IDE, el paquete ESP32 y las bibliotecas detalladas. Abrir `firmware/firmware.ino`, conservando su carpeta `src/` con todos los módulos.
+ Seleccionar *ESP32 Dev Module* y el puerto de la placa. Compilar y cargar el programa por USB. Si la placa no aparece, comprobar el cable de datos y el controlador correspondiente a su conversor USB-serie.
+ Abrir el monitor a 115200 baudios y reiniciar. Mantener el dispositivo inmóvil durante la calibración inicial. Comprobar los avisos de sensores, DMP y dirección del Access Point.
+ En una terminal ubicada en `web/`, ejecutar `python3 -m http.server 8000 --bind 127.0.0.1`. Mantener esa terminal abierta y entrar desde un navegador con WebGL a `http://127.0.0.1:8000`.
+ Conectar la computadora a `ManoDMP` con la clave `mano1234`. Que la red no proporcione Internet no impide usar el prototipo. La página se sirve desde la propia computadora; el ESP32 proporciona el WebSocket y no aloja el sitio.
+ En la página, verificar `ws://192.168.4.1:81`, pulsar *Conectar* y seleccionar el filtro. Si la IP impresa por serie difiere, utilizarla en la URL. Servir la página por HTTP local evita la combinación de una página HTTPS con un WebSocket sin cifrar.
+ Para los modos magnéticos, calibrar el magnetómetro si no existe una calibración válida o cambió el montaje. Girar durante 20 segundos y comprobar el resultado en el monitor serie. Luego ubicar la mano en una posición de partida y pulsar *Fijar referencia*.
+ Mover el conjunto y observar ambas manos y las curvas. Al cambiar de filtro o recalibrar, volver a fijar la referencia antes de comenzar una nueva comparación.

Para volver a generar el informe se requiere Typst y acceso inicial a los paquetes declarados en `documentacion/typst/configuracion.typ`. Desde la raíz del repositorio, el comando es `typst compile --root . documentacion/entregas/EF/EF.typ documentacion/entregas/EF/EF.pdf`. Deben conservarse los archivos de imagen y el esquema incluidos en la entrega.

=== Caso de uso: comparar la orientación con y sin referencia magnética

El caso de uso parte de la función de selección y comparación descripta en la sección 2. Intervienen el usuario, la aplicación web, el ESP32 y los dos sensores. Como condición inicial, el firmware debe estar cargado, el DMP iniciado y la computadora conectada al Access Point. Para la segunda parte se requiere una calibración magnética válida.

#figure(
  {
    set text(size: 10pt)
    table(
      columns: (0.35fr, 1.4fr, 3.2fr),
      inset: 6pt,
      stroke: 0.4pt,
      table.header([*Paso*], [*Participante*], [*Acción y respuesta*]),
      [1], [Usuario → web], [Conecta y elige complementario sin magnetómetro.],
      [2], [Web → ESP32], [Envía el comando de selección. `manejarComando()` llama a `filtroCambiarModo()`.],
      [3],
      [Sensores → ESP32],
      [La interrupción señala un paquete. `mpuLeerPaquete()` recupera la orientación DMP y las mediciones.],

      [4],
      [ESP32],
      [`procesarPaquete()` inicializa o actualiza el complementario sin campo magnético y prepara una de cada dos muestras.],

      [5],
      [ESP32 → web],
      [`enviarMuestra()` transmite cuaterniones. `onDato()` aplica la referencia y actualiza modelos y curvas.],

      [6],
      [Usuario],
      [Fija referencia y realiza una secuencia de reposo y giro. Observa la evolución relativa de yaw y de la inclinación.],

      [7],
      [Usuario → web],
      [Selecciona complementario con magnetómetro y vuelve a fijar referencia tras la reinicialización.],

      [8],
      [ESP32 y web],
      [La nueva estimación incorpora el campo del QMC5883L. Se repite el movimiento y se compara el comportamiento visible.],
    )
  },
  caption: [Secuencia de interacción para comparar los dos modos complementarios.],
  kind: table,
)

El resultado esperado es observar dos estimaciones simultáneas y el efecto de incorporar la referencia magnética. Para que la comparación tenga valor experimental deben mantenerse la duración, la secuencia de movimientos y el entorno. Una perturbación magnética o una referencia inicial distinta modifica el resultado. La captura visual complementa el ensayo, pero no reemplaza el registro de datos y condiciones cuando se busca obtener conclusiones cuantitativas.

== Validación disponible y limitaciones

En las pruebas iniciales de adquisición se registraron 1500 muestras durante 29,926 s, con una frecuencia media de 50,090 Hz y sin errores I²C. El ensayo se realizó antes de incorporar el magnetómetro y corresponde a una etapa previa de lectura, por lo que no valida la frecuencia ni la estabilidad del sistema final con DMP, filtros y Wi-Fi.

En ese registro en reposo las medias del giroscopio fueron −0,022842, 0,000215 y −0,006985 rad/s para X, Y y Z. Su presencia motivó el tratamiento de los sesgos y la calibración. No se trasladan esas mediciones a una afirmación de exactitud de la versión final, que utiliza otra organización de adquisición y calibración automática.

La revisión de los fuentes confirma la implementación de las rutas de estimación, los comandos y la visualización. Queda pendiente registrar ensayos finales de reposo prolongado, rotaciones conocidas y movimientos combinados para comparar deriva, dispersión y respuesta. Sin esos registros no es posible concluir que Kalman o el complementario sea superior en el prototipo entregado.

Además de las restricciones ya descriptas para Kalman, calibración y sincronización, se identificaron las siguientes limitaciones de integración:

- El temporizador de indicadores en `main.js` intenta escribir los valores de ángulos en elementos que no existen en `index.html`. Cuando hay datos, esto interrumpe ese bloque antes de actualizar el valor numérico de divergencia. El procesamiento de muestras, los modelos y los gráficos se ejecutan por otra ruta, pero el indicador requiere completar esa integración.
- La aplicación contempla mensajes de inicio y finalización de calibración que el firmware no envía. El resultado debe comprobarse por serie; el aviso de la página puede permanecer visible al terminar.
- La recalibración del DMP bloquea temporalmente el bucle y puede afectar la conexión. No hay reconexión automática del cliente web.
- No se invalida automáticamente la referencia visual al reiniciar un filtro. Es necesario volver a fijarla después de cambiar el modo o calibrar.
- El registro CSV no tiene controles operativos en la página. Las variables internas de grabación no equivalen a una función de exportación disponible para el usuario.

Estas observaciones delimitan lo que puede demostrarse con la versión documentada. El sistema reúne la adquisición, el procesamiento y las herramientas visuales necesarias para realizar la comparación, mientras que la caracterización cuantitativa final y los puntos de integración señalados permanecen como tareas de cierre.

= Documentación relacionada


/* Incluir fotos de las partes físicas construidas del sistema. Incluir capturas de pantalla de la interfaz web que se haya construido. En todos los casos, indicar a qué parte/s corresponden de las que se describen en las secciones anteriores.

Crear un video de no más de 3 minutos con al menos la funcionalidad explicada en la sección anterior. Este video no reemplaza nada de lo anterior ni le agrega información a lo anterior, sino que lo complementa. Incluir en esta sección el enlace al video en algún sistema de almacenamiento de videos (youtube, vimeo, etc.) o archivos (dropbox, Mega, etc.) desde donde se pueda ver y/o descargar, asegurándose que no sea necesario ningún tipo de información o tarea extra como clave, registro (login) en el sistema, etc. Se recomienda que el formato sea .mp4 en el caso de usar almacenamiento de archivos como Dropbox o Mega.

Agregar en esta sección el enlace a la bitácora, donde han documentado los avances/experimentos/etc. de manera cronológica y al sistema de almacenamiento y versionado de código fuente desde donde se pueda obtener todo el código del proyecto.

Agregar en esta sección el enlace al sistema de almacenamiento/repositorio de código utilizado.
*/

== Registro físico del sistema

Las fotografías de la @fig-montaje corresponden al armado preliminar sobre placa perforada: muestran la disposición de los módulos y las tiras de pines que permiten retirarlos. Documentan el soporte de los componentes de la sección 2, pero no se presentan como evidencia del guante terminado.

#figure(
  grid(
    columns: (1fr, 1fr),
    gutter: 10pt,
    image("../../imagenes/montaje.jpg", width: 100%, height: 6cm, fit: "contain"),
    image("../../imagenes/montaje_mano.jpg", width: 100%, height: 6cm, fit: "contain"),
  ),
  caption: [Disposición preliminar de los módulos y referencia de su tamaño sobre la mano.],
) <fig-montaje>

#completar([Fotografía del montaje final sobre el guante:])
#completar([Fotografía de detalle de módulos, conexiones y alimentación:])

== Interfaz de visualización

La @fig-interfaz muestra una captura conservada durante el desarrollo de la interfaz. Corresponde al subsistema de visualización de las dos estimaciones. Los controles y el alcance de la versión de código actual se detallan en la sección 3; la captura histórica no reemplaza el registro de su funcionamiento final.

#figure(
  image("../../imagenes/interfaz_v2.jpg", width: 100%),
  caption: [Captura de la interfaz durante el desarrollo.],
) <fig-interfaz>

#completar([Captura de la interfaz final recibiendo datos del prototipo:])

== Video, bitácora y código fuente

El video final debe mostrar el caso de uso de comparación entre modos, incluir el prototipo físico y la interfaz, y tener una duración máxima de tres minutos. El enlace debe permitir visualizarlo o descargarlo sin registro ni contraseña.

#completar([Enlace al video de demostración final:])

El código fuente y la documentación se entregan mediante el #link("https://github.com/tpII/2026-a5-mano-simulada-dmp")[repositorio del proyecto]. La bitácora se encuentra en la #link("https://github.com/tpII/2026-a5-mano-simulada-dmp/wiki/BITACORA")[wiki del repositorio]. Estos enlaces permiten acceder al material complementario; las explicaciones necesarias para reconstruir y utilizar el sistema están incluidas en este informe.

#pagebreak()
#counter(heading).update(0)
#set heading(numbering: "A.1.")
= Materiales y presupuesto  /*TODO: agregar guante*/

En la @tab-materiales se presenta la lista de materiales y presupuesto del proyecto.
La cátedra proporcionó el ESP32 y dos unidades del módulo MPU9250, con los que se realizaron las primeras pruebas. Cuando se determinó que no era posible utilizarlos, el equipo adquirió el MPU6050 y el magnetómetro QMC5883L como dispositivos provisionales para los ensayos. Tras el cambio de propuesta, pasaron a ser los sensores definitivos.


#set text(size: 11pt)

La @tab-materiales presenta los componentes necesarios para reconstruir el prototipo. Los importes se conservan como valores de referencia documentados durante el desarrollo, expresados en pesos argentinos; no representan una cotización nueva de los proveedores al momento de leer el informe.

#figure(
  {
    set text(size: 10pt)
    table(
      columns: (0.55fr, 2.8fr, 1fr, 1fr),
      inset: 5pt,
      stroke: 0.4pt,
      table.header([*Cant.*], [*Descripción / referencia*], [*Unitario*], [*Subtotal*]),
      [1],
      [#link(
        "https://www.mercadolibre.com.ar/esp32-nodemcu-wroom32-38-pines-usbc-wifi-bluetooth-arduino/up/MLAU5001930260?pdp_filters=item_id:MLA3878662278",
      )[ESP32 NodeMCU WROOM-32]],
      [\$20.700],
      [\$20.700],
      [1],
      [#link("https://www.zur3d.com.ar/producto/mpu-6050-acelerometro-giroscopio-3-ejes/")[Módulo MPU6050]],
      [\$6.000],
      [\$6.000],
      [1],
      [#link(
        "https://www.mercadolibre.com.ar/sensor-magnetico-3-ejes-hmc5883l-brujula-i2c-candy-ho-arduino-gy273/p/MLA46859560",
      )[Módulo QMC5883L]],
      [\$7.266],
      [\$7.266],
      [1], [Guante para el montaje], [], [],
      [1], [Placa perforada], [\$4.000], [\$4.000],
      [2], [Tiras de pines hembra], [\$1.000], [\$2.000],
      [1], [Tira de pines macho], [\$1.000], [\$1.000],
      [1], [Juego de cables Dupont ×10], [Disponible], [No valuado],
      [1], [Cable MicroUSB de alimentación y programación], [Disponible], [No valuado],
      [1], [Batería/fuente portátil, opcional], [Disponible], [No valuado],
      table.cell(colspan: 3, align: right, fill: luma(235))[*Subtotal de componentes valuados*], [*\$40.966*],
    )
  },
  caption: [Materiales y presupuesto de referencia del prototipo. El precio del guante queda reservado para completar.],
  kind: table,
) <tab-materiales>

La cátedra proporcionó el ESP32 y dos módulos MPU9250 utilizados durante las pruebas. Estos últimos no forman parte del hardware final y no se incluyen en el presupuesto de reconstrucción. El equipo adquirió el MPU6050 y el QMC5883L; la placa perforada y las tiras de pines suman otros \$7.000. El subtotal valuado aportado por el equipo es de \$20.266, sin sumar el guante ni los materiales disponibles sin precio registrado.

#completar([Precio del guante y referencia de compra:])
#completar([Referencias de compra y fecha de los valores de placa perforada y pines:])
#completar([Total actualizado, una vez incorporado el guante:])

No se incluyen computadora ni dispositivo de acceso, de acuerdo con la plantilla de la cátedra. El cable MicroUSB corresponde a la placa utilizada; la publicación del ESP32 se conserva como referencia económica y no define el conector del ejemplar provisto. La alimentación portátil es opcional y debe ser compatible con la entrada de la placa. No se agregan capacitores externos al listado del montaje documentado.

El sistema utiliza una aplicación local y la red creada por el ESP32, por lo que no requiere servicios en la nube ni suscripciones.
