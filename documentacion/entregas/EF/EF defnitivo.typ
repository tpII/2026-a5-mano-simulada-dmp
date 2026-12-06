#import "../../typst/configuracion.typ": informe

#show: informe.with(titulo: "Informe Final")

// Los espacios de cierre se conservan por pedido del grupo.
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
El  proyecto tiene como objetivo principal comparar dos métodos diferentes para calcular la orientación tridimensional, analizar cómo se comporta cada uno y estudiar los errores que pueden aparecer durante su funcionamiento, especialmente la deriva (drift), los efectos producidos por las vibraciones y las imprecisiones de los sensores.

Para lograrlo se desarrolló un sistema compuesto por un microcontrolador ESP32, un sensor MPU6050 y un magnetómetro QMC5883L. Estos componentes se encuentran montados sobre una placa perforada y sujetos mediante una cinta elástica ajustable. 

Para la visualización se desarrolló una interfaz web que se ejecuta localmente en una computadora y se conecta al ESP32. Esta interfaz permite lograr una comparación visual de la orientación calculada, y tres gráficos que comparan los ángulos de roll, pitch y yaw obtenidos.

El sistema calcula la orientación de la mano mediante dos rutas independientes que se ejecutan en paralelo:

- Ruta A (DMP): Utiliza el procesador digital de movimiento (Digital Motion Processor) integrado en el sensor inercial MPU6050, el cual fusiona internamente las mediciones del acelerómetro y el giroscopio para entregar la orientación como cuaternión. 

- Ruta B (Procesamiento por software): Procesa las mediciones crudas obtenidas por los sensores mediante algoritmos en el microcontrolador. Permite alternar en tiempo real entre un filtro complementario (con o sin corrección magnética) y un filtro de Kalman con un magnetómetro externo para estabilizar el eje de yaw.

Si bien en el Plan de Proyecto inicial se propuso utilizar un sensor MPU9250 de 9 ejes, las dificultades para conseguirlo y el mal funcionamiento de las unidades disponibles llevaron a adoptar como solución definitiva la combinación de un sensor MPU6050 (acelerómetro y giroscopio de 3 ejes con DMP) junto a un magnetómetro QMC5883L. Ambos módulos se conectan mediante el bus I²C a un microcontrolador ESP32.

El ESP32 opera como punto de acceso Wi-Fi (Access Point) y servidor WebSocket, transmitiendo las orientaciones estimadas a una computadora a una frecuencia objetivo de 50 Hz. Finalmente, una interfaz web local desarrollada con Three.js y Chart.js muestra simultáneamente dos modelos tridimensionales de la mano, uno por cada ruta de estimación, junto con gráficos comparativos de los ángulos de roll, pitch y yaw, permitiendo evaluar sus diferencias bajo distintas condiciones de movimiento.


= Presentación esquemática del proyecto
== Procesos y funciones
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

== Esquema conexiones de hardware 

El hardware está compuesto por una placa de desarrollo ESP32, un módulo MPU6050 y un magnetómetro QMC5883L. Los tres módulos se montan sobre una placa perforada, que permite realizar las conexiones y mantener el conjunto integrado.

Ambos sensores se conectan al ESP32 mediante el bus I²C y comparten las líneas de datos (SDA), reloj (SCL), alimentación de 3,3 V y masa (GND). Además, el pin INT del MPU6050 se conecta a GPIO23 para indicar la disponibilidad de nuevos paquetes del DMP. La @fig-conexiones muestra el esquema del montaje y la Tabla  @tab-pines detalla la asignación de pines.

#figure(
  image("esquema-conexiones.svg", width: 100%),
  caption: [Esquemático de conexiones entre los tres módulos.],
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
) <tab-pines>

El MPU6050 utiliza la dirección I²C `0x68`, determinada por el nivel bajo del pin AD0, que en el módulo utilizado se mantiene mediante su configuración interna. os pines auxiliares XDA y XCL del MPU6050 y DRDY del magnetómetro no se utilizan. La lectura del magnetómetro se realiza desde el ciclo de adquisición, sin necesidad de una interrupción adicional.

La alimentación de la placa se realiza mediante USB, que también permite programar el ESP32. Los módulos se conectan a la placa perforada mediante pines hembra, por lo que pueden reemplazarse sin modificar el resto del montaje.

= Documentación del software del proyecto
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

=== Carga de firmware

Para cargar el programa en el ESP32, se debe abrir el archivo firmware/firmware.ino desde Arduino IDE.

En el IDE se selecciona la placa ESP32 Dev Module y el puerto correspondiente al dispositivo conectado por USB. Luego se compila el proyecto y se carga el programa en la placa.

Una vez finalizada la carga, se puede abrir el monitor serie a 115200 baudios para observar los mensajes de inicialización y comprobar que el sistema reconozca los sensores.

=== Inicialización y calibración

Al iniciar el sistema, se debe mantener el dispositivo quieto durante la calibración inicial del MPU6050, procurando que su eje Z quede alineado con la dirección de la gravedad, esto permite establecer las condiciones iniciales para la estimación de orientación.

Cuando se utilizan los filtros que incorporan el magnetómetro, también es necesario calibrar el QMC5883L. Para ello, se utiliza la opción de *Calibrar Magnetómetro* en la interfaz y se gira lentamente el dispositivo en todas las distintas direcciones durante aproximadamente 20 segundos. Durante este procedimiento se recomienda alejarlo de imanes, objetos metálicos y otras fuentes de interferencia magnética.

=== Ejecución de la interfaz web

La interfaz se ejecuta desde la computadora y recibe los datos enviados por el ESP32 mediante WebSocket. Para iniciarla, primero se debe abrir una terminal dentro de la carpeta web/ del proyecto y ejecutar:

`python3 -m http.server 8000 --bind 127.0.0.1`

Luego, desde un navegador, se ingresa a la dirección:

`http://127.0.0.1:8000`

Con la placa encendida, la computadora debe conectarse a la red Wi-Fi creada por el ESP32:

`Red: ManoDMP
Contraseña: mano1234`

Una vez conectada, se utiliza la dirección WebSocket `ws://192.168.4.1:81` para establecer la comunicación con el dispositivo. La interfaz permite iniciar y finalizar la conexión mediante sus controles.

La página web y sus bibliotecas se encuentran almacenadas localmente, por lo que no se necesita conexión a Internet para utilizar el sistema.

=== Verificación del funcionamiento

Una vez establecida la conexión, se puede comprobar el funcionamiento observando los siguientes elementos:

La interfaz indica que se estableció la conexión con el ESP32.

Los modelos 3D responden a los movimientos realizados con el dispositivo.

Se reciben muestras de los sensores, con una frecuencia de transmisión prevista de aproximadamente 50 Hz.


Los gráficos de roll, pitch y yaw se actualizan a medida que se reciben nuevas muestras.

Si los modelos no responden o los gráficos no se actualizan, se recomienda comprobar que la placa esté encendida, que la computadora esté conectada a la red ManoDMP y que la dirección WebSocket configurada sea la correcta. También se puede revisar el monitor serie para detectar posibles errores durante la inicialización.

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

== Caso de uso
A continuación se detalla el caso de uso en que el usuario selecciona el filtro kalman.
#figure(
  image("../../imagenes/kalman_caso_uso.png", width: 100%),
  caption: [
    Caso de uso para la selección del filtro Kalman.
  ],
  kind: image,
) <fig-caso-de-uso>

El caso comienza cuando el usuario elige "Kalman" en el selector de filtro de la interfaz. El evento onchange invoca con.filtro("kalman") (conexion.js), que guarda el filtro activo y envía al ESP32, por WebSocket, el comando {"cmd":"filtro","valor":"kalman"}.

En el firmware, manejarComando() (wifi_ws.cpp) interpreta el mensaje y llama a filtroCambiarModo(MODO_KALMAN). Esta función actualiza la variable global modo y pone filtroIniciado en false, de modo que el próximo paquete reinicie los filtros desde la lectura actual del sensor.

Luego se ejecuta el ciclo principal. Cuando el MPU6050 termina de procesar una muestra, activa su pin INT y la interrupción isrDmp() marca paqueteListo = true y actualiza las variables de tiempo y número de muestra. En loop(), mpuLeerPaquete() lee por I²C el cuaternión del DMP junto con las lecturas crudas del acelerómetro y el giroscopio, y magLeer() obtiene el campo magnético del QMC5883L. Con filtroIniciado en false, filtroIniciar() calcula roll y pitch a partir del acelerómetro y el yaw a partir del magnetómetro, y con ellos inicializa kalmanIniciar().

En los paquetes siguientes, filtroActualizar() llama a kalmanActualizar(). Esta función predice roll, pitch y yaw integrando las velocidades angulares del giroscopio, y corrige roll y pitch con el acelerómetro (solo si su módulo es cercano a 1 g) y el yaw con el magnetómetro. Finalmente, enviarMuestra() convierte los ángulos del filtro en un cuaternión mediante kalmanCuaternion() y envía un JSON con ambos cuaterniones (DMP y software).

En la interfaz, onDato() (main.js) recibe el paquete, aplica la referencia, orienta las dos manos 3D, calcula los ángulos de Euler, y agrega los datos a los gráficos.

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

= Evaluación de objetivos y alcance

Al finalizar el proyecto, se compararon los requerimientos definidos en el Plan de Proyecto con las funcionalidades implementadas en el prototipo final. A partir de esta evaluación, se identificaron los objetivos cumplidos, aquellos que debieron modificarse y las funcionalidades adicionales incorporadas durante el desarrollo.

== Objetivos cumplidos
- Adquisición de mediciones de los sensores: Se implementó la lectura del acelerómetro, giroscopio y magnetómetro mediante el ESP32 y el protocolo I²C. La adquisición se realiza a una frecuencia de 100 Hz, utilizando interrupciones del sensor para detectar nuevos datos.

- Estimación de orientación mediante el DMP: Se incorporó el procesamiento interno del MPU6050, que proporciona una estimación de la orientación mediante cuaterniones.

- Estimación independiente por software: Se implementaron filtros que calculan una segunda estimación de la orientación a partir de las mediciones de los sensores, sin utilizar los resultados del DMP.

- Transmisión inalámbrica de datos: Se estableció una comunicación Wi-Fi entre el ESP32 y la computadora mediante un servidor WebSocket. Se transmite una muestra de cada dos paquetes adquiridos, con una frecuencia objetivo de 50 Hz.

- Visualización y comparación de las estimaciones: Se desarrolló una interfaz web que muestra simultáneamente ambas orientaciones mediante modelos 3D de manos y gráficos de los ángulos roll, pitch y yaw.

- Selección de métodos de estimación: Se incorporaron tres alternativas de filtrado seleccionables desde la interfaz: filtro complementario sin magnetómetro, filtro complementario con magnetómetro y filtro de Kalman.

- Comunicación mediante I²C: Se utilizó este protocolo para conectar el ESP32 con los sensores y adquirir sus mediciones.

== Objetivos modificados

Uso del sensor MPU9250: El plan original contemplaba utilizar un único módulo MPU9250, que integra acelerómetro, giroscopio y magnetómetro. Para este proyecto se reemplazó por un MPU6050, que incorpora acelerómetro, giroscopio y DMP, junto con un magnetómetro externo QMC5883L. De esta manera, se mantuvieron las capacidades de medición necesarias, aunque con una configuración de hardware diferente a la prevista.

== Funcionalidades agregadas

Durante el desarrollo se incorporaron características que no estaban contempladas en los requerimientos iniciales y que permitieron mejorar el funcionamiento y la utilización del sistema.

- Calibración del magnetómetro: Se desarrolló una rutina de calibración que obtiene los valores mínimos y máximos de cada eje del QMC5883L, calcula las correcciones correspondientes y almacena los parámetros en la memoria no volátil del ESP32.

- Recalibración del DMP: Se incorporó la posibilidad de solicitar desde la interfaz una nueva calibración de los offsets del acelerómetro y el giroscopio del MPU6050, sin necesidad de reiniciar el dispositivo.

- Alineación de referencia inicial: Se agregó el botón *Fijar referencia*, que permite tomar la orientación actual como punto de partida y comparar las variaciones de ambas estimaciones desde una misma referencia.

- Montaje: Se integraron los componentes electrónicos en una placa perforada sujeta mediante una cinta elástica al dorso de la mano, facilitando el uso y la demostración del prototipo.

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
