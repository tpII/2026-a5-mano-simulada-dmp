#import "../../typst/configuracion.typ": informe

#show: informe.with(
  titulo: "Informe Final",
)

= Descripción general del proyecto
/*Enfocar la descripción mayormente en términos de objetivos/funcionalidad. Identificar a) qué fue propuesto originalmente, b) qué fue propuesto/modificado a partir de las evaluaciones de la cátedra y c) qué fue determinado por otras decisiones de desarrollo hasta completar el proyecto tal como se entrega. No detallar lo que luego estará en secciones subsiguientes de este informe, sino dejar las indicaciones correspondientes en esta sección para ser luego explicadas en el resto del informe.*/


= Presentación esquemática del proyecto 
/*Actualización completa de proyecto tal como se entrega, en dos esquemas gráficos:
1.- Gráfico de procesos y funciones del proyecto, identificando cuáles fueron implementadas por el grupo de desarrollo y cuáles son utilizadas de otras fuentes. Consultar con cada docente el nivel de detalle requerido. Dependiendo del docente y del proyecto en particular, pueden requerirse gráficos de casos de uso relacionándolo con el gráfico de procesos y funciones del proyecto. 
2.- Esquemático de conexiones del hardware utilizado para construir el sistema. Todos los módulos/”breakouts” utilizados deben identificarse de manera explícita en el gráfico.
Identificar qué funcionalidades y requerimientos de los enumerados en informes anteriores pueden demostrarse cumplidos, cuáles de manera parcial y cuáles se agregaron si ese fuera el caso. */


= Documentación del software del proyecto 
/*Se debe indicar para cada carpeta y archivo su contenido y explicación de lo implementado y/o configurado en el mismo, no incluir código fuente en este informe a menos que se considere estrictamente necesario (corroborar con el docente a cargo). Se sugiere incluir en el código los comentarios necesarios para asociar la descripción hecha en esta sección en el código fuente propiamente dicho. En el caso de archivos de código fuente (.c, .cpp, .py, etc.), se deben listar las funciones y el objetivo de cada una de ellas.

En general, para todos los proyectos debe haber una descripción de cómo replicarlo, debe quedar claro cómo (re)construir el proyecto completo, además de la instalación del software.

Para los proyectos desarrollados con hardware Arduino-NodeMCU-ESP8266-ESP32:
- Identificar la instalación de manejadores de placa/s instaladas en el IDE de Arduino.
- Identificar la versión de manejador de placa utilizada en el IDE de Arduino y la configuración de nombre de placa con la cual se genera y carga el binario en la placa desde el IDE de Arduino. 
- Identificar todas las bibliotecas/librerías que tuvieron que ser instaladas, que deben ser entregadas junto con el código fuente, dado que en un paso posterior otro grupo deberá reconstruir el proyecto para su continuación/mejora/etc. Además, aclarar si se pudieron utilizar de manera directa como parte del proyecto o tuvieron que ser instaladas en el IDE de Arduino. 

Detallar al menos un caso de uso o un diagrama de secuencia utilizando como punto de partida una función del proyecto de las que se describieron en la Sección 2, de manera tal que se pueda asociar la funcionalidad del proyecto con el software y hardware involucrados. En caso de duda, consultar y acordar con el docente a cargo del proyecto.*/


= Documentación relacionada 
/* Incluir fotos de las partes físicas construidas del sistema. Incluir capturas de pantalla de la interfaz web que se haya construido. En todos los casos, indicar a qué parte/s corresponden de las que se describen en las secciones anteriores.

Crear un video de no más de 3 minutos con al menos la funcionalidad explicada en la sección anterior. Este video no reemplaza nada de lo anterior ni le agrega información a lo anterior, sino que lo complementa. Incluir en esta sección el enlace al video en algún sistema de almacenamiento de videos (youtube, vimeo, etc.) o archivos (dropbox, Mega, etc.) desde donde se pueda ver y/o descargar, asegurándose que no sea necesario ningún tipo de información o tarea extra como clave, registro (login) en el sistema, etc. Se recomienda que el formato sea .mp4 en el caso de usar almacenamiento de archivos como Dropbox o Mega.

Agregar en esta sección el enlace a la bitácora, donde han documentado los avances/experimentos/etc. de manera cronológica y al sistema de almacenamiento y versionado de código fuente desde donde se pueda obtener todo el código del proyecto.

Agregar en esta sección el enlace al sistema de almacenamiento/repositorio de código utilizado.
*/

#pagebreak()

#counter(heading).update(0)
#set heading(numbering: "A.1.")
= Materiales y Presupuesto                              /*TODO: agregar guante*/

En la @tab-materiales se presenta la lista de materiales y presupuesto del proyecto.

La cátedra proporcionó el ESP32 y dos unidades del módulo MPU9250, con los que se realizaron las primeras pruebas. Cuando se determinó que no era posible utilizarlos, el equipo adquirió el MPU6050 y el magnetómetro QMC5883L como dispositivos provisionales para los ensayos. Tras el cambio de propuesta, pasaron a ser los sensores definitivos.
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
    table.cell( colspan: 3, fill: luma(235), align: right, [*Total*]),
    table.cell( fill: luma(235), align: right, [*\$40.966*]),
  ),
  caption: [Materiales necesarios para el desarrollo del prototipo y su disponibilidad.],
  kind: table,
) <tab-materiales>

Para el montaje del sistema fue necesario comprar además el guante, la placa perforada y las tiras de pines, por un total de \$7.000. Los demás materiales ya estaban disponibles, por lo que no se incluye su costo.

En la propuesta inicial se contemplaban tres capacitores de desacople. Durante la etapa de pruebas se comprobó que no eran necesarios, ya que correspondían a pines del MPU6050 que no se utilizaron en el proyecto final, por lo que se eliminaron del presupuesto.

El proyecto no requiere servicios en la nube ni suscripciones, ya que la interfaz web se ejecuta de forma local y el ESP32 funciona como Access Point.

El costo total del proyecto es de \$40.966, de los cuales sólo \$20.266 fueron aportados por el equipo, ya que el ESP32 fue provisto por la cátedra.