#import "../../typst/configuracion.typ": informe

#show: informe.with(titulo: "Informe Final")

#let completar(etiqueta) = block(width: 100%, inset: 9pt, stroke: 0.5pt + luma(170))[
  *#etiqueta* #v(0.5cm)
]
#let ficha(archivo, cuerpo) = block(breakable: false)[
  #set par(spacing: 0.9em)
  *#archivo*
  #linebreak()
  #cuerpo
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

== Procesos y funciones
/* Gráfico de procesos y funciones del proyecto
identificando cuáles fueron implementadas y cuáles son de otras fuentes
Pueden requerirse gráficos de casos de uso relacionándolo con el gráfico de procesos y funciones del proyecto.*/

El sistema se organiza en tres etapas: adquisición de las mediciones, estimación de la orientación y visualización. La @fig-esquema-general resume el funcionamiento del proyecto.

#figure(
  image("../../imagenes/diagrama_bloque_2.png", width: 100%),
  caption: [
    Diagrama de bloques del proyecto.
  ],
  kind: image,
) <fig-esquema-general>

=== Adquisición
Las mediciones provienen de dos sensores conectados al mismo bus I²C.

El MPU6050 integra un acelerómetro y un giroscopio de tres ejes, y un procesador digital de movimiento (DMP). El acelerómetro mide la aceleración, de la que puede obtenerse la dirección de la gravedad. El giroscopio mide la velocidad angular. El DMP es un procesador interno que combina ambas mediciones y entrega la orientación como cuaternión mediante una FIFO, a 100 Hz. Como solo dispone de acelerómetro y giroscopio, su estimación de yaw no tiene referencia absoluta y puede derivar.

El QMC5883L es un magnetómetro de tres ejes que mide el campo magnético. Como este campo da una dirección de referencia horizontal, permite corregir el yaw, que el acelerómetro no puede observar.

El manejo del magnetómetro fue implementado por el equipo, mientras que para el MPU6050 se utilizó la biblioteca I2Cdevlib. `I2Cdev.h` encapsula el acceso a los registros por I²C, y `MPU6050_6Axis_MotionApps20.h` contiene el firmware del DMP que se carga en el sensor durante la inicialización, junto con las funciones para extraer los datos de la FIFO.

=== Comunicación con los sensores
La comunicación es bidireccional. El ESP32 es el maestro del bus I²C y en este protocolo toda transferencia la inicia el maestro, que para leer un dato primero escribe la dirección del registro y luego recibe su contenido. Los sensores se comunican con el ESP32 para transmitir los datos correspondientes.

Para saber cuándo hay datos nuevos, el MPU6050 activa su pin INT cada vez que el DMP deja un paquete en la FIFO. El flanco ascendente dispara una rutina de interrupción que solo levanta un flag, y el bucle principal realiza la lectura. En cada paquete se obtiene el cuaternión del DMP y las lecturas crudas de acelerómetro y giroscopio. Los datos del magnetómetro se leen solo si la lectura del MPU6050 fue correcta y el filtro activo los necesita. El QMC5883L se configura en modo continuo a 100 Hz y rango de ±8 G, de modo que cada lectura entrega una medición reciente. Se accede a él con la biblioteca `Wire` de Arduino, mediante código propio del equipo.

=== Estimación de la orientación
Antes de estimar la orientación, las mediciones se acondicionan. Los valores enteros del acelerómetro y giroscopio se convierten a g y a rad/s dividiéndolos por la sensibilidad correspondiente al rango configurado, que se consulta al sensor tras inicializar el DMP. Los offsets se corrigen en los registros del propio MPU6050 con `CalibrateAccel` y `CalibrateGyro` (6 ciclos de refinamiento), que se ejecutan al iniciar y a pedido desde la interfaz.

Las lecturas del magnetómetro se mantienen en cuentas del conversor, sin pasar a unidades físicas, ya que los filtros solo usan la dirección del campo. La calibración, iniciada desde la interfaz e implementada por el grupo, se calcula en el ESP32 y se guarda en su memoria no volátil (NVS).

Para cada paquete, el firmware actualiza el filtro del modo seleccionado, ambos implementados por el equipo de desarrollo. La estimación por software no usa el cuaternión del DMP, que solo se reenvía a la interfaz.

==== Filtro complementario
Se implementó un filtro complementario sobre cuaterniones siguiendo la formulación de Mahony. El cuaternión se obtiene integrando la velocidad angular del giroscopio, que es precisa en el corto plazo pero deriva. Esa integración se corrige con el error entre las direcciones medidas y las estimadas de la gravedad y, si está habilitado, del campo magnético, que son referencias estables en el largo plazo:

$ bold(omega)_"mes" = sum_i k_i bold(v)_i times hat(bold(v))_i $

$ dot(hat(bold(q))) = 1/2 hat(bold(q)) ⊗ p(bold(omega)_y - hat(bold(b)) + k_P bold(omega)_"mes"), quad dot(hat(bold(b))) = -k_I bold(omega)_"mes" $

Solo se usa el acelerómetro cuando su módulo es cercano a 1 g (entre 0,7 g y 1,3 g), para ignorar los instantes con aceleraciones propias del movimiento.

==== Filtro de Kalman
Se usan tres filtros de Kalman independientes, uno por cada eje (roll, pitch y yaw). Cada uno tiene un estado compuesto por su ángulo $theta$ y el sesgo del giroscopio $b$.

En la predicción, el ángulo se integra con la velocidad angular, ya convertida a velocidades de Euler y corregida por el sesgo estimado. El sesgo se supone constante en el modelo.

$ theta_k = theta_(k-1) + (omega_k - b_(k-1)) dot Delta t, quad b_k = b_(k-1) $

En la corrección, la medición $z$ es el ángulo de referencia: el acelerómetro para roll y pitch, y el magnetómetro para yaw. Esta medición solo observa el ángulo y no el sesgo, pero el error del sesgo se acumula en el ángulo al integrar. Por eso la ganancia de Kalman $K$ tiene dos componentes, y la diferencia entre la medición y el ángulo predicho corrige los dos estados:

$ K = P H^T / (H P H^T + R), quad H = mat(1, 0) $

$ theta <- theta + K_0 (z - theta), quad b <- b + K_1 (z - theta) $

De este modo, si el giroscopio tiene un sesgo, la predicción se desvía de la medición siempre en el mismo sentido, el término $K_1 (z - theta)$ se acumula y la estimación de $b$ converge al sesgo real.

=== Comunicación con la interfaz
El ESP32 crea su propia red Wi-Fi (_Access Point_, red `ManoDMP`), por lo que el sistema no depende de un router y la interfaz se conecta directamente al ESP32. Sobre esa red, el ESP32 actúa como servidor WebSocket en el puerto 81. Se eligió WebSocket porque mantiene una única conexión abierta y bidireccional.

Cada muestra es un objeto JSON con un contador (`n`), la marca de tiempo del ESP32 en milisegundos (`t`) y las dos orientaciones como cuaterniones $[w, x, y, z]$: la del DMP (`dmp`) y la del filtro activo (`sw`). Si no hay ningún cliente conectado, el mensaje no se arma.

El DMP entrega unos 100 paquetes por segundo y se transmite uno de cada dos, para una frecuencia objetivo de 50 Hz. Los filtros procesan todos los paquetes, lo que mejora la integración del giroscopio. La frecuencia efectiva depende de la atención del bucle, de la FIFO y de la red, y se muestra en la interfaz.

La comunicación es bidireccional. El ESP32 envía las muestras y la interfaz envía comandos en JSON para elegir el filtro (`comp`, `mag` o `kalman`) y para pedir la calibración del sensor o del magnetómetro.

=== Visualización
La interfaz es una página web local que se conecta por WebSocket al ESP32. Para cada muestra recibida se muestran dos manos construidas por código con Three.js a partir de los cuaterniones recibidos y se actualizan tres gráficos, uno por roll, pitch y yaw, que superponen ambas estimaciones sobre una ventana de las últimas 400 muestras y escala fija de ±180°. Los ángulos de Euler se calculan a partir del cuaternión en los ejes del guante.

Además, como el yaw absoluto del DMP y el del filtro no tienen por qué coincidir, la intrfaz cuenta con un botón _Fijar referencia_ que guarda la orientación actual de cada estimación. Desde ese momento se muestra la rotación relativa a ella, sin la parte de yaw de la referencia, de modo que ambas manos partan alineadas.

== Conexiones del hardware
/* 2.- Esquemático de conexiones del hardware utilizado para construir el sistema. Todos los módulos/”breakouts” utilizados deben identificarse de manera explícita en el gráfico.*/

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
/* Identificar qué funcionalidades y requerimientos de los enumerados en informes anteriores pueden demostrarse cumplidos, cuáles de manera parcial y cuáles se agregaron si ese fuera el caso. */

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
/*Se debe indicar para cada carpeta y archivo su contenido y explicación de lo implementado y/o configurado en el mismo, no incluir código fuente en este informe a menos que se considere estrictamente necesario.*/
El software de este proyecto tiene dos grandes secciones: el firmware, que corre en el ESP32, y la interfaz web, que corre local en cualquier computadora.

== Organización y funciones del firmware
La carpeta `firmware/` contiene el programa que se compila y carga en el ESP32. Sus archivos se organizan por responsabilidad. Los encabezados asociados declaran los tipos, variables compartidas y funciones que utiliza cada módulo.

#figure(
  align(center)[
    #block(
      fill: luma(245),
      inset: 12pt,
      radius: 4pt,
    )[
      #set text(font: "DejaVu Sans Mono", size: 9pt)
      #raw(
        read("../../typst/estructura_firmware.txt"),
        block: true,
        lang: "text"
      )
    ]
  ],
  kind: image,
  caption: [Estructura de directorios y archivos del proyecto.]
)

A continuación, se detallan las funciones de cada archivo y su objetivo.

#ficha([`firmware.ino`], [
  `setup()` configura serie, I²C, sensores, calibración inicial y red.
  
  `loop()` atiende el WebSocket, ejecuta solicitudes de calibración pendientes y lee los paquetes cuando están disponibles. 
  
  `procesarPaquete()` convierte unidades, determina el intervalo de tiempo para las integrales, inicializa o actualiza el filtro y decide si enviar según el número de paquetes para mantener la frecuencia deseada.
])

#ficha([`src/sensores/mpu6050.cpp`], [
  `isrDmp()` es la rutina de interrupción del DMP, registra tiempo, incrementa el contador y activa el flag `paqueteListo` dentro de una sección crítica, ya que el incremento del contador no es una operación atómica.
  
  `mpuIniciar()` verifica la conexión, inicializa el DMP, calibra, habilita la interrupción y obtiene los factores de conversión. 
  
  `mpuRecalibrar()` detiene el DMP, repite la calibración, limpia la FIFO y reinicia el filtro. 
  
  `mpuLeerPaquete()` toma el tiempo y contador previamente actualizados en la interrupción, lee el cuaternión del DMP y los valores crudos de aceleración y giro.
])

#ficha([`src/sensores/qmc5883l.cpp`], [
  `magIniciar()` configura el período de set/reset y el modo de medida por I²C. 
  
  `magLeer()` lee seis bytes, reconstruye los tres enteros, acumula datos si se está calibrando o aplica offset y escala.
  
  `yawDesdeMag()` proyecta el campo según roll y pitch y calcula el rumbo con compensación de inclinación.
])

#ficha([`src/calibracion/calibracion_mag.cpp`], [
  `magComenzarCalibracion()` reinicia extremos y tiempo, `magActualizarCalibracion()` acumula mínimos/máximos y comprueba el plazo, y `magFinalizarCalibracion()` valida amplitudes, calcula parámetros y reinicia el filtro si el resultado es aceptado.
  
  `magGuardarCalibracion()` almacena los parámetros en NVS y `magCargarCalibracion()` recupera un conjunto válido.
])

#ficha([`src/filtros/filtros.cpp`], [
  `filtroIniciar()` obtiene la inclinación inicial con el acelerómetro y el rumbo magnético, e inicializa las tres alternativas.
  
  `filtroActualizar()` actualiza únicamente el modo activo, llamando a la funcion propia de cada filtro.
  
  `filtroCambiarModo()` registra una nueva selección y solicita reinicializar. 
  
  `elegirCuaternionSoftware()` copia o construye el cuaternión del modo seleccionado para transmitirlo.
])

#ficha([`src/filtros/complementario.cpp`], [
  Se declara el tipo `Complementario`, con su cuaternión y acumuladores.

  `complementarioIniciar()` construye el cuaternión inicial y pone en cero el error acumulado.
  
  `complementarioActualizar()` calcula correcciones con gravedad y, opcionalmente, magnetismo, realimenta la velocidad, integra y normaliza.
])

#ficha([`src/filtros/kalman.cpp`], [
  El encabezado define `Kalman1D`, el cual contiene para cada eje su ángulo, bias, última velocidad angular calculada, matriz de covarianza P y los factores de confiabilidad de cada sensor.

  Las funciones internas son `kalman1dIniciar()`, que configura estado, covarianza y ruido de un eje, `kalman1dPredecir()` que propaga ángulo y covarianza para la última medición y `kalman1dCorregir()` que calcula ganancia, innovación, estado y covarianza corregidos.
  
  Las funciones que utiliza `filtros.cpp` para poder controlar el filtro son `kalmanIniciar()` que inicializa los tres ejes con los valores que recibe como parámetro, `kalmanActualizar()` que transforma velocidades y llama a las funciones de predición y corrección para cada eje y `kalmanCuaternion()` que convierte los ángulos estimados y devuelve el cuaternión actual.
])

#ficha([`src/matematica/matematica.cpp`], [
  Contiene las funciones auxiliares que se utilizan para el manejo de los ángulos.   `normalizarAngulo()` lleva un ángulo a ±π, `cuatDesdeEuler()` convierte roll, pitch y yaw a un cuaternión y `normalizarCuat()` ajusta su norma a uno si es distinta de cero.
])

#ficha([`src/comunicacion/wifi_ws.cpp`], [
  `wifiIniciar()` crea el Access Point y configura el servidor, `eventoWs()` informa conexiones/desconexiones por serie y deriva mensajes de texto, `enviarMuestra()` prepara el JSON y lo distribuye si hay clientes y `enviarError()` comunica un error a la interfaz.
])

== Organización y funciones de la aplicación web
La carpeta `web/` contiene una aplicación estática. Las bibliotecas se incluyen localmente para que la visualización no dependa de Internet.

#figure(
  align(center)[
    #block(
      fill: luma(245),
      inset: 12pt,
      radius: 4pt,
    )[
      #set text(font: "DejaVu Sans Mono", size: 9pt)
      #raw(
        read("../../typst/estructura_web.txt"),
        block: true,
        lang: "text"
      )
    ]
  ],
  kind: image,
  caption: [Estructura de directorios y archivos de la interfaz web.]
)

#ficha([`index.html` y `estilos/estilo.css`], [
  El HTML define la escena, los tres gráficos y los controles de conexión, selección y calibración. Declara el mapa de importación de Three.js y carga Chart.js. La hoja de estilos organiza el panel, los estados y las adaptaciones a pantallas angostas. No contienen funciones propias de adquisición o filtrado.
])

#ficha([`js/main.js`], [
  Integra escena, conexión, gráficos y controles. `crearRef()` obtiene la referencia de yaw; `$()` busca elementos del documento y `f1()` da formato a ángulos. `etiqueta()` crea rótulos de ejes. `ejesCuerpo()` construye las guías de cada mano. `vistaInicial()` restablece cámara. `sensorAThree()` reordena el cuaternión. `onDato()` procesa recepción, referencia, modelos, ángulos y divergencia. `reiniciarSerie()` limpia contadores y gráficos. Los manejadores de botones envían comandos o ajustan la vista. Un observador adapta el lienzo, el bucle de animación interpola las orientaciones y dos temporizadores actualizan gráficos e indicadores. Se conserva un estado de grabación sin controles que lo activen.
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

#ficha([`vendor/`], [
  `three.module.js` y `three.core.js` contienen Three.js revisión 186 para la simulación de las manos. `chart.umd.min.js` contiene Chart.js 4.6.1, que se utiliza para los gráficos comparativos que muestran el ángulo de cada estimación para cada eje. Son dependencias de terceros y sus funciones internas no fueron implementadas por el grupo.
])

== Reconstrucción y puesta en funcionamiento
/*En general, para todos los proyectos debe haber una descripción de cómo replicarlo, debe quedar claro cómo (re)construir el proyecto completo, además de la instalación del software.*/

/*Para los proyectos desarrollados con hardware Arduino-NodeMCU-ESP8266-ESP32:
- Identificar la instalación de manejadores de placa/s instaladas en el IDE de Arduino.
- Identificar la versión de manejador de placa utilizada en el IDE de Arduino y la configuración de nombre de placa con la cual se genera y carga el binario en la placa desde el IDE de Arduino. 
- Identificar todas las bibliotecas/librerías que tuvieron que ser instaladas, que deben ser entregadas junto con el código fuente, dado que en un paso posterior otro grupo deberá reconstruir el proyecto para su continuación/mejora/etc. Además, aclarar si se pudieron utilizar de manera directa como parte del proyecto o tuvieron que ser instaladas en el IDE de Arduino. 

Detallar al menos un caso de uso o un diagrama de secuencia utilizando como punto de partida una función del proyecto de las que se describieron en la Sección 2, de manera tal que se pueda asociar la funcionalidad del proyecto con el software y hardware involucrados. En caso de duda, consultar y acordar con el docente a cargo del proyecto.*/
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
= Materiales y Presupuesto

En la @tab-materiales se presenta la lista de materiales y presupuesto del proyecto. La cátedra proporcionó el ESP32 y dos unidades del módulo MPU9250, con los que se realizaron las primeras pruebas. Cuando se determinó que no era posible utilizarlos, el equipo adquirió el MPU6050 y el magnetómetro QMC5883L como dispositivos provisionales para los ensayos. Tras el cambio de propuesta, pasaron a ser los sensores definitivos.

#figure(
  table(
    columns: (0.8fr, 2.6fr, 0.9fr, 1.1fr),
    align: (x, y) => if y == 0 { center } else { (center, left, center, right).at(x) },
    inset: 5pt,
    stroke: 0.5pt,
    table.header([*Cantidad*], [*Descripción*], [*Disponible*], [*Precio unitario*]),
    [1], [#link("https://www.mercadolibre.com.ar/esp32-nodemcu-wroom32-38-pines-usbc-wifi-bluetooth-arduino/up/MLAU5001930260?pdp_filters=item_id:MLA3878662278")[ESP32 NodeMCU WROOM-32]], [Sí], [\$20.700],
    [1], [#link("https://www.zur3d.com.ar/producto/mpu-6050-acelerometro-giroscopio-3-ejes/")[MPU6050]], [Sí], [\$6.000],
    [1], [#link("https://www.mercadolibre.com.ar/sensor-magnetico-3-ejes-hmc5883l-brujula-i2c-candy-ho-arduino-gy273/p/MLA46859560")[Magnetómetro QMC5883L]], [Sí], [\$7.266],
    [1], [Guante para montaje del sistema], [Pendiente], [A definir],
    [1], [Juego de cables Dupont x10], [Sí], [—],
    [1], [Cable MicroUSB para alimentación y programación], [Sí], [—],
    [1], [OPCIONAL: Batería para alimentación portátil], [Sí], [—],
    [1], [Placa perforada para el montaje de componentes], [Sí],[\$4.000],
    [2], [Tiras de pines hembra], [Sí],[\$1.000],
    [1], [Tira de pines macho], [Sí],[\$1.000],
    [1], [Elástico x50cm], [Sí],[\$1.250],
    table.cell( colspan: 3, fill: luma(235), align: right, [*Total*]),
    table.cell( fill: luma(235), align: right, [*\$42.216*]),
  ),
  caption: [Materiales necesarios para el desarrollo del prototipo y su disponibilidad.],
  kind: table,
) <tab-materiales>

Para el montaje del sistema fue necesario comprar además el elástico, la placa perforada y las tiras de pines, por un total de \$8.250. Los demás materiales ya estaban disponibles, por lo que no se incluye su costo.

En la propuesta inicial se contemplaban tres capacitores de desacople. Durante la etapa de pruebas se comprobó que no eran necesarios, ya que correspondían a pines del MPU6050 que no se utilizaron en el proyecto final, por lo que se eliminaron del presupuesto.

El proyecto no requiere servicios en la nube ni suscripciones, ya que la interfaz web se ejecuta de forma local y el ESP32 funciona como Access Point.

El costo total del proyecto es de \$42.216, de los cuales sólo \$21.516 fueron aportados por el equipo, ya que el ESP32 fue provisto por la cátedra.