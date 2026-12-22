# Tripply

Aplicación móvil en Flutter para convertir los recuerdos de viaje de un año en vídeos animados a partir de las fotografías de la galería.

## Privacidad

Las fotografías, la detección de viajes y el almacenamiento de los viajes se gestionan localmente en el dispositivo. Tripply no utiliza servidores propios para recibir fotografías ni historiales de viajes. Para identificar destinos, el geocodificador del sistema operativo puede consultar servicios externos con nombres de lugares o coordenadas.

## Historias de usuario

### HU-01. Importar o introducir viajes

Como usuario, quiero poder conceder acceso a mi galería o introducir mis viajes manualmente para crear mi Wrapped anual.

- Si concedo el acceso, Tripply utiliza los metadatos de fecha y ubicación de las fotografías para identificar viajes.
- Si deniego el acceso, puedo introducir los destinos y las fechas de mis viajes manualmente.

La implementación solicita permiso de lectura de la galería y de sus metadatos GPS. Admite acceso limitado, muestra propuestas de viajes que se pueden corregir antes de guardarlas y almacena los viajes localmente. El detector intenta inferir una ubicación habitual a partir de días de fotografía separados en el tiempo, excluye las fotos tomadas dentro de 50 km de esa ubicación y separa los viajes cuando hay más de cuatro días sin fotos geolocalizadas o se detecta el regreso. Si no puede inferir la ubicación habitual, propone grupos temporales para revisión. El nombre del destino se resuelve mediante el geocodificador del dispositivo cuando está disponible.

### HU-02. Crear un Wrapped de un año

Como usuario, quiero elegir un año y generar un nuevo Wrapped con los viajes que realicé durante ese periodo.

- En el modo galería, el usuario puede seleccionar el año actual o cualquier año anterior hasta el de la fotografía accesible más antigua, aunque no tenga ubicación GPS.
- Los viajes se muestran según el año seleccionado, incluyendo aquellos que abarcan el cambio de año.
- En el modo manual, puedo indicar el año de los viajes que quiero recopilar.
- Puedo generar una vista previa del Wrapped del año seleccionado con los viajes confirmados, ordenados cronológicamente.
- Puedo guardar nuevos Wrappeds localmente y consultarlos desde Mis Wrappeds. Cada Wrapped conserva una copia de los viajes seleccionados en el momento de guardarlo.

### HU-03. Generar la animación del viaje

Como usuario, quiero ver los recorridos de mis viajes en un mapa animado y poder exportar el Wrapped como un vídeo para compartir en redes sociales.

- Los viajes se representan en orden cronológico.
- El sistema selecciona una animación de coche, avión o barco según las características del trayecto, incluida su distancia.
- La detección del medio de transporte requiere definir reglas de estimación, especialmente para los trayectos marítimos.
- La animación utiliza un mapa físico de Natural Earth incluido como recurso local (dominio público), con rutas aproximadas basadas en las coordenadas guardadas de origen y paradas.
- El cálculo orientativo selecciona avión a partir de 1.000 km por tramo. Los tramos más cortos con un cruce relevante de agua se representan en barco y el resto en coche. Los viajes de ubicación única se muestran con un marcador.
- El vídeo se genera en el dispositivo en MP4 H.264, 720 × 1280 (9:16) a 30 fps. Una vez exportado se guarda en el almacenamiento de Tripply y se puede compartir mediante el selector del sistema.

### HU-04. Mostrar estadísticas anuales

Como usuario, quiero ver un resumen de mis viajes al finalizar la animación.

- Kilómetros recorridos durante el año.
- Horas de desplazamiento durante el año.
- Número de viajes realizados durante el año.

Cuando los datos de distancia o duración reales no estén disponibles, se mostrarán valores estimados.

### HU-05. Importar fotografías desde Google Fotos y Fotos en iCloud

Como usuario, quiero que Tripply pueda consultar las fotografías y los álbumes accesibles en Google Fotos y Fotos en iCloud para detectar también los viajes cuyos recuerdos están almacenados en la nube y crear un Wrapped más completo.

- Puedo autorizar el acceso a cada servicio compatible de forma independiente.
- Tripply analiza las fechas, ubicaciones y álbumes disponibles en las fotografías autorizadas para detectar viajes.
- Las fotografías de la nube se combinan con las de la galería local, evitando duplicados.
- Puedo revisar y confirmar las propuestas de viajes y sus ubicaciones antes de guardarlas.
- Las fechas disponibles de las fuentes autorizadas se tienen en cuenta al elegir el año del Wrapped.
- Si no concedo acceso a un servicio, puedo continuar con la galería local o introducir viajes manualmente.

## Desarrollo local

El proyecto está configurado para Android e iOS.

Desde la raíz del repositorio, instala las dependencias y ejecuta la aplicación en un dispositivo o emulador conectado.

```sh
flutter pub get
flutter devices
flutter run
```

Para verificar el código y ejecutar las pruebas.

```sh
flutter analyze
flutter test
```

Para compilar la aplicación de iOS se necesita macOS con Xcode.
