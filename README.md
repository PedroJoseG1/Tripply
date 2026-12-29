# Tripply

Aplicación móvil en Flutter para convertir los recuerdos de viaje de un año en vídeos animados a partir de las fotografías de la galería.

## Acerca de Pibardos Labs

**Tripply** es una aplicación de **Pibardos Labs**, el estudio independiente detrás del proyecto. Puedes contactarnos en **pibardoslabs@gmail.com**.

- **Web:** https://pedrojoseg1.github.io/Tripply/
- **Web de Pibardos Labs:** https://josemanuelluque.github.io/PibardosLabsWebsite/
- **Política de privacidad:** https://pedrojoseg1.github.io/Tripply/legal/privacidad.html ([English](https://pedrojoseg1.github.io/Tripply/legal/privacy.html))
- **Términos de uso:** https://pedrojoseg1.github.io/Tripply/legal/terminos.html ([English](https://pedrojoseg1.github.io/Tripply/legal/terms.html))
- **Aviso legal, sobre nosotros y soporte:** https://pedrojoseg1.github.io/Tripply/legal/aviso-legal.html ([English](https://pedrojoseg1.github.io/Tripply/legal/legal-notice.html))
- **Apoyar el proyecto:** https://ko-fi.com/pibardoslabs
- **Textos legales (fuente Markdown y cómo regenerarlos):** [`docs/legal/`](docs/legal/README.md)
- **Publicación en Google Play y App Store (checklists, Data safety y App Privacy):** [`docs/store/`](docs/store/README.md)
- **Licencia del código:** propietaria, todos los derechos reservados — [`LICENSE`](LICENSE); avisos de componentes y servicios de terceros en [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).

La app incluye el acceso a los textos legales en **Inicio → Legal y privacidad**. Las páginas legales del sitio se generan desde `docs/legal/` con `python tool/build_legal_pages.py`.

> **Nota:** Pibardos Labs es el nombre de dos desarrolladores independientes, no una sociedad; por eso el aviso legal no incluye NIF/CIF ni domicilio. Si en el futuro se constituye una sociedad o las tiendas solicitan datos de verificación de *trader*, actualiza el aviso legal y los datos de las tiendas. Conviene revisar los textos con un asesor legal antes de publicar. Ver `docs/legal/README.md` y `docs/store/README.md`.

## Privacidad

Las fotografías, la detección de viajes y el almacenamiento de los viajes se gestionan localmente en el dispositivo. Tripply no utiliza servidores propios para recibir fotografías ni historiales de viajes. Para identificar destinos, el geocodificador del sistema puede consultar servicios externos por Internet con coordenadas de las fotos, nombres de lugares extraídos de los álbumes y localidades introducidas a mano. La música incluida (pistas CC0) y los archivos elegidos en el dispositivo se reproducen y se procesan localmente; las canciones elegidas se guardan solo en el sandbox de la app. La app puede mostrar anuncios mediante el SDK de Google AdMob, que puede recopilar identificadores del dispositivo y datos de uso según la configuración de privacidad de cada plataforma. También utiliza Firebase Analytics (Google Analytics for Firebase) para medir el uso de la app y el rendimiento de los anuncios; el detalle está en la política de privacidad.

## Historias de usuario

### HU-01. Importar o introducir viajes

Como usuario, quiero poder conceder acceso a mi galería o introducir mis viajes manualmente para crear mi Wrapped anual.

- Si concedo el acceso, Tripply utiliza los metadatos de fecha y ubicación de las fotografías para identificar viajes.
- Si deniego el acceso, puedo introducir los destinos y las fechas de mis viajes manualmente.
- En cada viaje detectado o creado puedo elegir qué fotos se incluyen y cuáles no, añadir fotos de mi galería que falten y seleccionar una foto de portada del viaje. Las fotos excluidas no cuentan en el viaje, el Wrapped ni el vídeo, y la portada del viaje se usa como primera foto del destino.

La implementación solicita permiso de lectura de la galería y de sus metadatos GPS. Admite acceso limitado, muestra propuestas de viajes que se pueden corregir antes de guardarlas y almacena los viajes localmente. El detector intenta inferir una ubicación habitual a partir de días de fotografía separados en el tiempo, excluye las fotos tomadas dentro de 50 km de esa ubicación y separa los viajes cuando hay más de cuatro días sin fotos geolocalizadas o se detecta el regreso. Si no puede inferir la ubicación habitual, propone grupos temporales para revisión. El nombre del destino se resuelve mediante el geocodificador del dispositivo cuando está disponible.

#### Importar la Cronología de Google Maps

- Android: abre Ajustes del dispositivo → Ubicación → Servicios de ubicación → Cronología → Exportar datos de la Cronología. En el menú Compartir, selecciona **Tripply** para importar el historial y analizar automáticamente las fotos. También puedes compartir el JSON guardado desde el gestor de archivos. [Ayuda de Google](https://support.google.com/maps/answer/6258979?co=GENIE.Platform%3DAndroid).
- Desde Tripply, pulsa **Cómo exportar** y después **Abrir ajustes de Google** para acceder a la configuración de Cronología o a los ajustes de ubicación disponibles en tu dispositivo Android.
- iPhone: abre Google Maps → perfil → Ajustes → Contenido personal o Ubicación y privacidad → Exportar datos de la Cronología y guarda el archivo en Archivos. [Ayuda de Google](https://support.google.com/maps/answer/6258979?co=GENIE.Platform%3DiOS).
- En Tripply, pulsa **Importar Cronología**, selecciona el archivo JSON y concede acceso a las fotos que quieras analizar. También se admiten exportaciones JSON antiguas de Google Takeout.
- Las fotografías sin GPS se relacionan con visitas registradas en su fecha y hora o posiciones cercanas en el tiempo (hasta 20 minutos). Para fotografías con fecha aproximada, la ubicación debe ser consistente durante el día.
- Revisa las fotos y confirma las ubicaciones propuestas antes de guardar el viaje. Puedes reemplazar o eliminar la Cronología importada desde la aplicación.

La importación, las coincidencias y la identificación de ciudades a partir de la Cronología se realizan en el dispositivo. Para estas últimas se utiliza un [catálogo de lugares de Natural Earth](https://www.naturalearthdata.com/downloads/10m-cultural-vectors/10m-populated-places/) de dominio público incluido en la aplicación.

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
- Al pulsar «Generar Wrapped», se revisan los viajes y se elige un transporte por cada tramo entre paradas. El mapa y el vídeo muestran el vehículo elegido para cada tramo (coche, bus, tren, avión o barco).
- Si un viaje ya tiene un transporte guardado, aparece preseleccionado. Los cambios de esta revisión se guardan en el Wrapped.
- El mapa físico de Natural Earth se lee en el dispositivo. El coche, el bus y el tren se trazan por tierra y el barco por agua, respetando el contorno de las costas. Las paradas se conservan para las fotos y los vehículos arrancan y terminan en puntos compatibles con el medio.
- Tripply utiliza los puntos compatibles de la Cronología como referencias para calcular el recorrido y guarda la geometría resultante en el Wrapped. Los kilómetros corresponden a los tramos animados. La ruta es una estimación del viaje y puede diferir del itinerario exacto.
- La cámara sigue el vehículo 3D y lo mantiene en el centro del mapa. Al mostrar las fotos de una parada, el mapa conserva la posición de llegada y el siguiente tramo empieza en ese mismo punto.
- El coche y el bus simulan la suspensión y el cambio de inclinación al acelerar, frenar y girar. El barco se balancea con el oleaje y deja una estela. El movimiento se suaviza al llegar a cada parada.
- En los vuelos, el globo gira bajo el avión. La ruta sigue la superficie de la Tierra y los tramos tras el horizonte quedan ocultos.
- Si no hay una conexión plausible en el medio elegido se indica el tramo afectado. Si solo se conoce el destino, se muestra un marcador.
- Al llegar a una parada se muestran las fotos de ese lugar y el recorrido continúa desde allí. Se utilizan las coordenadas de la cámara y las ubicaciones confirmadas. Las fotos sin ubicación en un viaje con varias paradas aparecen como recuerdos del viaje al final del recorrido.
- Para Wrappeds antiguos sin transporte elegido, el cálculo orientativo selecciona avión a partir de 1.500 km. Los trayectos más cortos con un cruce relevante de agua se representan en barco y el resto en coche. Los viajes de ubicación única se muestran con un marcador.
- El vídeo se genera en el dispositivo en MP4 H.264 a 30 fps y se puede exportar en tres formatos: vertical 9:16 (720 × 1280), cuadrado 1:1 (1080 × 1080) y horizontal 16:9 (1280 × 720). Una vez exportado se guarda en el almacenamiento de Tripply, se puede guardar en la galería del dispositivo (carpeta «Tripply» en Películas/Vídeos) y se puede compartir directamente con Instagram o TikTok si están instalados, usando el selector del sistema como alternativa.
- El vídeo incluye una portada inicial con título editable (por defecto «Mi <año>») y foto de portada elegible entre las del Wrapped, fotos de cada destino con transiciones suaves y nombre y fechas superpuestos, y una pantalla final de estadísticas (kilómetros, viajes, destinos y días de viaje).
- Hay 3 temas visuales (Atardecer, Noche y Postal) con paleta y tipografía propias, y los ajustes de portada y tema se guardan por Wrapped en un archivo local del sandbox. La vista previa y el MP4 usan el mismo renderer.
- En Android e iOS, el selector de música incluye nueve grabaciones de dominio público bajo [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/deed.es). Pulsa el botón de reproducción para escuchar o pausar una pista y toca el título para elegirla. Las pistas se escuchan sin conexión y se incorporan al vídeo. Los [créditos y las fuentes](THIRD_PARTY_NOTICES.md#music) identifican cada MP3 de Freesound.
- En iOS y Android se puede elegir una canción del dispositivo con el selector del sistema. El archivo se copia al sandbox de la app y se incrusta como audio AAC en el MP4, recortado o repetido con fundidos según la duración del vídeo (badge «Queda en el vídeo», con aviso de que la red social puede silenciarlo por derechos de autor). La opción «Sin música» exporta el vídeo en silencio y la animación sigue funcionando en silencio si el audio falla.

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

## Mapas sin conexión

El mapa físico, el contorno de las costas y el catálogo de lugares se incluyen en la aplicación a partir de [Natural Earth](https://www.naturalearthdata.com/), de dominio público. Los recorridos se trazan en el dispositivo sobre estos polígonos de tierra y agua: el coche, el bus y el tren se mantienen por tierra y el barco por agua, sin consultar redes de carreteras ni servicios externos. El recorrido calculado se conserva en el Wrapped.

## Compra única para quitar la marca de agua

En «Personalizar vídeo» se ofrece quitar la marca de agua de todos los Wrappeds. Tras la compra, el interruptor permite volver a mostrarla. Las versiones con y sin marca se exportan en rutas distintas. La compra se restaura con la misma cuenta de la tienda y se comprueba al abrir la app. La preferencia visual se guarda en el dispositivo.

Para venderla, registra el producto `tripply_remove_watermark` en [Google Play Console](https://developer.android.com/google/play/billing/one-time-products) como compra única no consumible y en [App Store Connect](https://developer.apple.com/help/app-store-connect/manage-in-app-purchases/set-a-price-for-an-in-app-purchase/) como compra no consumible. Configura el precio de España en **1,99 €** y activa el producto en ambas tiendas. La app muestra el precio localizado que devuelve la tienda. La compra en iOS utiliza StoreKit 2 y requiere iOS 15 o posterior.

## Anuncios de AdMob

Android usa el ID de aplicación `ca-app-pub-3074994670279747~8381467441` y el bloque «Banner principal» `ca-app-pub-3074994670279747/6844548162` en producción. Los modos debug y profile usan los [IDs de prueba de Google](https://developers.google.com/admob/flutter/test-ads). Los valores de producción se pueden sustituir con `ADMOB_ANDROID_APP_ID` y `ADMOB_ANDROID_BANNER_ID` mediante `--dart-define`.

En iOS, el destino Runner define `ADMOB_IOS_APP_ID` para `GADApplicationIdentifier` en `ios/Runner/Info.plist`. La configuración Release usa `ca-app-pub-3074994670279747~4956751423` y el bloque «Banner Principal IOS» `ca-app-pub-3074994670279747/9544386205`. Debug y Profile usan los [IDs de prueba de iOS](https://developers.google.com/admob/ios/test-ads). El bloque de producción admite el parámetro `--dart-define=ADMOB_IOS_BANNER_ID=...`. La lista de redes de atribución de iOS procede de la [guía del SDK de Google](https://developers.google.com/admob/ios/quick-start?hl=es).

El [banner adaptable en línea](https://developers.google.com/admob/flutter/banner/inline-adaptive) ocupa el ancho disponible y tiene una altura máxima de 120 puntos en iOS y 120 dp en Android. Está al final de las listas de inicio y detalle del Wrapped, separado de los controles por 32 puntos o dp.

El [SDK de consentimiento de Google](https://developers.google.com/admob/flutter/privacy) actualiza el estado al iniciar la app y muestra el formulario cuando corresponde. Configura los mensajes en «Privacidad y mensajes» de AdMob. La app solo solicita anuncios si el SDK lo permite y ofrece las opciones de privacidad en Inicio cuando son necesarias.

En Android, el diálogo «Crear Wrapped» ofrece el [anuncio recompensado](https://developers.google.com/admob/flutter/rewarded) de pantalla completa «Bonificación al generar video» (`ca-app-pub-3074994670279747/1561279357`). La opción «Ver anuncio» genera el vídeo con marca de agua cuando AdMob confirma la recompensa. La compra única permite crear todos los vídeos sin ese anuncio y quitar la marca de agua.

En Release, `ADMOB_ANDROID_REWARDED_ID` permite sustituir el bloque de Android y `ADMOB_IOS_REWARDED_ID` configura el de iOS mediante `--dart-define`. Debug y Profile usan los bloques de prueba de Google. Si el anuncio falla, se puede reintentar. Si falta el ID o el consentimiento impide solicitar anuncios, solo se puede exportar con una compra confirmada.

Para desactivar los anuncios en una compilación, usa `--dart-define=ADMOB_ENABLED=false`.

### Firebase Analytics y medición de anuncios

La app inicializa Firebase y Google Analytics for Firebase (`firebase_core` y
`firebase_analytics`) con el proyecto `tripply-a2d49` para medir el uso y el
rendimiento de los anuncios (eventos automáticos del SDK de Google Mobile Ads
como `ad_impression` y `ad_click`). La configuración está en
`lib/firebase_options.dart`, `android/app/google-services.json`,
`ios/Runner/GoogleService-Info.plist` y `firebase.json`.

En Firebase/AdMob hay que vincular las apps de AdMob (Android e iOS) al proyecto
`tripply-a2d49`, activar las métricas de usuario y activar el modo de
consentimiento de AdMob. La privacidad de este tratamiento se describe en
`docs/legal/es/privacidad.md` y `docs/legal/en/privacy.md`.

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
flutter analyze --no-fatal-infos
flutter test
```

Para compilar la aplicación de iOS se necesita macOS con Xcode.

### Integración continua

El flujo de GitHub Actions (`.github/workflows/flutter.yml`) ejecuta `flutter analyze --no-fatal-infos` y `flutter test` en cada `push` y `pull request`.

### Firma de release

La firma release se prepara con el keystore **fuera del repositorio**. `android/key.properties`, `*.jks` y `*.keystore` están ignorados por git; hay una plantilla en `android/key.properties.example`.

1. Genera el keystore fuera del repo (guárdalo en una carpeta segura, por ejemplo `~/keystores/`):

   ```sh
   keytool -genkey -v -keystore ~/keystores/tripply-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias tripply
   ```

2. Copia `android/key.properties.example` a `android/key.properties` y rellénalo con las contraseñas, el alias y la ruta absoluta al keystore. Nunca subas ese archivo ni el `.jks`.

3. Configura `signingConfigs.release` en `android/app/build.gradle.kts` leyendo `android/key.properties`, y asígnalo a `buildTypes.release` cuando se confirme el identificador definitivo de la app (`applicationId` y `namespace`). El cambio de identificador y la configuración de firma en Gradle están pendientes de que se confirme el identificador definitivo.
