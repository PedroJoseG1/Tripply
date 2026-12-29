# Google Play — lista de comprobación

Actualizado: 28 de diciembre de 2026. Verifica siempre los requisitos vigentes
en Play Console Help antes de enviar.

## 1. Ficha de Play Store

- **Nombre:** Tripply (máx. 30 caracteres).
- **Descripción corta y larga:** indicar que es una app para convertir fotos y
  viajes en un Wrapped en vídeo, que las fotos se procesan en el dispositivo y
  que contiene anuncios y una compra opcional para quitar la marca de agua.
- **Categoría:** Viajes y guías / Estilo de vida (elegir la que mejor encaje).
- **Correo de contacto:** pibardoslabs@gmail.com.
- **Sitio web:** https://pedrojoseg1.github.io/Tripply/
- **Política de privacidad:** https://pedrojoseg1.github.io/Tripply/legal/privacidad.html
  (o `/legal/privacy.html` si la ficha está en inglés).
- **Icono:** 512×512 px, PNG de 32 bits (usar el icono actual).
- **Gráfico destacado:** 1024×500 px.
- **Capturas:** mínimo 2 de teléfono; recomendable incluir 4–8 mostrando inicio,
  detección de viajes, selección de estilo y Wrapped.
- **Clasificación de contenido:** completar el cuestionario IARC. La app no
  contiene violencia, contenido sexual ni juego; sí publicidad y compras.
  Indicar que no está dirigida a público infantil.

## 2. App content (contenido de la app)

- **Privacidad:** URL de la política de privacidad anterior. Debe estar
  accesible sin iniciar sesión y enlazada también dentro de la app (ya está en
  **Inicio → Legal y privacidad**).
- **Acceso a la app:** «Todas las funciones de la app están disponibles sin
  iniciar sesión». Indicar que se puede probar creando un viaje manualmente si
  no se conceden permisos de galería.
- **Anuncios:** **Sí, contiene anuncios** (Google AdMob, banners y
  recompensados).
- **Compras integradas:** **Sí**; producto no consumible
  `tripply_remove_watermark` para quitar la marca de agua.
- **Eliminación de cuenta:** no hay cuentas ni registro, por lo que no aplica
  el requisito de eliminación de cuenta. Explicar que los datos locales se
  borran desde la app, limpiando el almacenamiento o desinstalando.
- **Seguridad de los datos:** ver sección 3.
- **Público objetivo:** seleccionar la franja de 13+ / 14+ que corresponda y
  **no** marcar audiencias infantiles; la app no está dirigida a menores de 14
  años y no cumple los requisitos de Families.
- **App de noticias:** no. **App de gobierno:** no. **COVID:** no.
- **Publicidad / relevancia especial:** declarar que contiene anuncios y
  compras; no hay acceso a ubicación del dispositivo, contactos, cámara ni
  micrófono.

## 3. Data safety — respuestas recomendadas

La app no transmite a Pibardos Labs las fotos, los viajes ni los archivos de
Cronología: se procesan en el dispositivo. Sin embargo, **el SDK de Google
Mobile Ads (AdMob) y Firebase Analytics (Google Analytics for Firebase)**
recopilan y comparten datos automáticamente con Google con fines de publicidad,
analítica y prevención del fraude. La declaración debe incluir esos datos de
SDK, aunque no tengas servidor propio.

Según la guía oficial de Google para el SDK de Mobile Ads (Legacy), los datos
recopilados y compartidos automáticamente son:

| Categoría Play Console | Datos | Recopilado | Compartido | Finalidades |
| --- | --- | --- | --- | --- |
| Ubicación | Ubicación aproximada (derivada de la IP) | Sí | Sí | Publicidad o marketing; Analítica; Prevención de fraudes, seguridad y cumplimiento |
| Actividad de la app | Interacciones con la app (aperturas, toques, visualizaciones de vídeo/anuncios) | Sí | Sí | Publicidad o marketing; Analítica; Prevención de fraudes, seguridad y cumplimiento |
| Información y rendimiento de la app | Diagnósticos (fallos, tiempo de inicio, bloqueos, consumo de energía) | Sí | Sí | Publicidad o marketing; Analítica; Prevención de fraudes, seguridad y cumplimiento |
| Dispositivo u otros identificadores | ID de publicidad de Android, App Set ID y otros identificadores de la app | Sí | Sí | Publicidad o marketing; Analítica; Prevención de fraudes, seguridad y cumplimiento |

Notas para rellenar el formulario:

- **Datos cifrados en tránsito:** AdMob usa TLS. Antes de marcar «Sí» para
  toda la aplicación, comprueba los demás flujos que transmitan datos, incluido
  el servicio de geocodificación.
- **Opcional / obligatorio:** evalúa cada tipo de dato según el control real
  del usuario en todas las regiones. La app admite viajes manuales sin
  conceder acceso a la galería. Revisa por separado los datos de AdMob.
- **Eliminación de datos:** no hay cuentas. El usuario puede eliminar sus datos
  locales desde la app o desinstalándola. Para datos de soporte o consultas,
  puede escribir a pibardoslabs@gmail.com. No prometas borrado de datos de
  AdMob que gestiona Google; remite a los controles de Google y del dispositivo.
- **Datos locales:** el análisis de imágenes, los archivos de Cronología y
  la música local no se declaran como recogidos si permanecen en el dispositivo.
  Al compartir un vídeo, comprueba la excepción para acciones iniciadas por
  el usuario. Evalúa por separado los metadatos que salen del dispositivo.
- **Ubicación precisa:** la app puede entregar al geocodificador coordenadas GPS
  de las fotos para identificar destinos o la ubicación habitual. Si el proveedor
  las transmite fuera del dispositivo, declara la recogida de ubicación precisa
  cuando el área sea inferior a 3 km². Indica «Funcionalidad de la aplicación».
  El permiso de ubicación actual del teléfono no determina esta respuesta.
- **Ubicación aproximada y texto:** revisa los nombres de lugares extraídos de
  los títulos de álbumes y las localidades que escribe el usuario. Si se envían
  al proveedor, clasifica la información por su contenido. Una ciudad puede
  revelar ubicación aproximada. Los textos buscados expresamente por el usuario
  pueden corresponder a «Historial de búsqueda en la aplicación».
- **Tratamiento temporal y uso compartido:** si los datos salen del dispositivo,
  inclúyelos en el formulario aunque el tratamiento sea temporal. Marca esa
  opción solo si el proveedor los mantiene en memoria durante la consulta.
  Comprueba si hay una excepción de uso compartido aplicable al proveedor o
  a la acción del usuario. La app no permite confirmar por sí sola el tiempo
  de conservación del proveedor.
- **Compras:** el pago y los datos de pago los gestiona Google Play; la app no
  recibe datos de tarjeta. Si Play Console pregunta por historial de compras,
  la app solo consulta el derecho de compra en el dispositivo; no lo envía a
  servidores propios.
- **Firebase Analytics:** añade el ID de instalación de Firebase y datos de uso
e interacciones de la app (eventos automáticos y `ad_impression` / `ad_click`
del SDK de Mobile Ads) para analítica, medición publicitaria y mejora del
producto. Las categorías principales coinciden con las anteriores (`Device or
other IDs` y `App activity > App interactions`); declara también el uso de
Firebase Analytics en la política de privacidad.
- La política de privacidad debe mencionar AdMob, Firebase Analytics, compras,
geocodificación y música local incluida en la app tal como está en
`docs/legal/es/privacidad.md`.

## 4. Permisos declarados en Android

Revisa que el manifiesto final solo pida lo necesario:

- `INTERNET`: anuncios y geocodificación.
- `READ_MEDIA_IMAGES`, `READ_MEDIA_VISUAL_USER_SELECTED`,
  `READ_EXTERNAL_STORAGE` (máx. API 32), `ACCESS_MEDIA_LOCATION`: acceso a fotos
  y sus metadatos para detectar viajes; acceso limitado permitido.
- `WRITE_EXTERNAL_STORAGE` (máx. API 28): guardar vídeos en versiones antiguas.
- `com.google.android.gms.permission.AD_ID`: publicidad de AdMob.
- No se solicita ubicación del dispositivo, cámara, micrófono ni contactos.

Antes de pedir acceso, la tarjeta «Detectar viajes» explica qué datos se leen
y qué consultas puede hacer el geocodificador. Si el análisis se inicia al
importar una Cronología o al cambiar los ajustes de detección, se muestra el
mismo aviso y el usuario debe pulsar «Analizar fotos».

### Declaración de acceso a fotos en Play Console

**Texto para `READ_MEDIA_IMAGES`**

> Tripply compara fechas y ubicaciones de la galería para detectar los viajes del año. El selector solo da acceso a las fotos elegidas y puede dejar viajes fuera. El análisis es local y no guardamos datos en servidores propios.

**Justificación ampliada**

> La función principal de Tripply es descubrir qué viajes hizo el usuario en
> el año que elija y crear un resumen en vídeo. Cuando el usuario inicia el
> análisis, Tripply compara las fechas y las ubicaciones disponibles en las
> fotos autorizadas, revisa los álbumes y agrupa las imágenes por viaje. La
> fecha de la foto más antigua determina desde qué año puede elegir.
>
> El selector de Android solo permite analizar las fotos que el usuario elige.
> Para incluir todos los viajes tendría que recordar cada uno y localizar sus
> fotos antes de que Tripply los detecte. Si omite un álbum, el resumen puede
> perder un viaje completo. El acceso amplio permite detectar esos viajes
> automáticamente. Con acceso limitado, Tripply analiza las fotos autorizadas.
> Si el usuario deniega el permiso, puede añadir los viajes a mano.
>
> Tripply analiza las fotos y guarda los viajes en el dispositivo. No subimos
> las imágenes a servidores propios ni almacenamos allí datos de la galería.
> Para identificar destinos, el geocodificador del sistema puede consultar
> coordenadas y nombres de lugares por Internet.

[Política de permisos de Google Play](https://support.google.com/googleplay/android-developer/answer/9888170?hl=es)
· [Selector de fotos de Android](https://developer.android.com/training/data-storage/shared/photopicker)

## 5. Compilación y firma

- Generar **Android App Bundle (.aab)** para Play:
  `flutter build appbundle --release` (con firma de release configurada).
- El `applicationId` y `namespace` ya están configurados como
  `com.pibardoslabs.tripply`. Mantener ese identificador al registrar la app en
  Play Console.
- La firma de release queda pendiente para más adelante: cuando se configure,
  usar un keystore guardado fuera del repositorio (ver `README.md` y
  `android/key.properties.example`). No subir `.jks`, `key.properties` ni
  contraseñas.
- Nivel de API objetivo: las apps nuevas y actualizaciones deben apuntar al
  nivel exigido por Google Play (API 36 / Android 16 para 2026); confirmar el
  valor con `flutter build appbundle` y Play Console.
- Rellenar la ficha de seguridad de datos y la información de la app antes de
  enviar a revisión.

## 6. Pruebas y lanzamiento

- Probar en un dispositivo real: permiso de galería, acceso limitado, análisis
  de fotos, creación manual, generación/exportación de vídeo, guardado en
  galería, compra, restauración, anuncio recompensado y enlaces legales.
- Si la cuenta de desarrollador es personal y nueva, Google Play puede exigir
  una prueba cerrada con un mínimo de testers durante 14 días antes de
  producción; comprobar el requisito vigente en Play Console.
- Empezar por **prueba interna**, luego cerrada y después producción.
- Revisar la verificación de desarrollador de Android para la distribución
  directa del APK desde la web (requisitos de 2026 para dispositivos
  certificados); la cuenta de Play Console sirve como referencia, pero consulta
  el procedimiento vigente.

## 7. AdMob y app-ads.txt

- `site/app-ads.txt` contiene:
  `google.com, pub-3074994670279747, DIRECT, f08c47fec0942fa0`
- AdMob lo busca en la **raíz del dominio** del sitio web del desarrollador.
  La web actual está en `https://pedrojoseg1.github.io/Tripply/`, por lo que
  `/app-ads.txt` en la raíz de `pedrojoseg1.github.io` no existe todavía.
  Opciones: dominio propio (por ejemplo `pibardoslabs.com`), repositorio de
  usuario `PedroJoseG1/PedroJoseG1.github.io` con `app-ads.txt`, o Firebase
  Hosting. Ver `docs/store/README.md`.
- Comprobar en AdMob → Apps → app-ads.txt que el archivo aparece como
  verificado (puede tardar 24 h o más).

## 8. Requisitos de la UE (DSA)

- Declarar la condición de **trader** en Play Console antes del **1 de febrero
  de 2027** (las cuentas nuevas deben hacerlo al crearse). La declaración
  afecta a toda la cuenta y a todas las apps.
- Si Pibardos Labs actúa como trader, se mostrarán el nombre/denominación,
  dirección, teléfono y correo en la ficha. Prepara esos datos en Play Console;
  el aviso legal de la web no incluye NIF/CIF ni domicilio mientras Pibardos
  Labs no sea una sociedad.
- Mantén actualizada la información de contacto del desarrollador.
