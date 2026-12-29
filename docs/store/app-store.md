# App Store — lista de comprobación

Actualizado: 27 de diciembre de 2026. Verifica siempre las guías y requisitos
vigentes de Apple antes de enviar.

## 1. App Store Connect

- **Nombre:** Tripply (máx. 30 caracteres).
- **Subtítulo y descripción:** indicar que convierte fotos y viajes en vídeos
  Wrapped, que las fotos se procesan en el dispositivo y que la app incluye
  anuncios y una compra opcional para quitar la marca de agua.
- **Categoría:** Viajes o Estilo de vida.
- **URL de soporte (obligatoria):**
  https://pedrojoseg1.github.io/Tripply/legal/aviso-legal.html
- **URL de política de privacidad (obligatoria):**
  https://pedrojoseg1.github.io/Tripply/legal/privacidad.html
  (o `/legal/privacy.html` para la ficha en inglés).
- **URL de marketing:** https://pedrojoseg1.github.io/Tripply/
- **Correo de contacto:** pibardoslabs@gmail.com.
- **Capturas:** iPhone 6,9" y 6,5" obligatorias (y iPad si se publica para iPad;
  la app es universal, revisa si quieres limitarla a iPhone o preparar capturas
  de iPad). Incluye inicio, detección de viajes, ajustes de estilo y Wrapped.
- **Icono de la app:** 1024×1024 px sin transparencia (ya existe en el catálogo
  de assets).

## 2. Privacidad y App Privacy

- La app debe enlazar la política de privacidad **dentro de la app** en un lugar
  fácilmente accesible (guía 5.1.1(i)): ya está en **Inicio → Legal y
  privacidad**, que enlaza la política en español o inglés según el idioma del
  dispositivo.
- **App Privacy (etiqueta de privacidad):** hay que declarar los datos que
  recopilan la app y sus SDK de terceros. La app no envía a Pibardos Labs fotos,
  viajes ni Cronología (se procesan en el dispositivo). El SDK de Google Mobile
  Ads (AdMob) sí recopila datos para publicidad, analítica y prevención del
  fraude. Según la guía de Google para el SDK de iOS, revisa y declara:

| Categoría Apple | Datos que puede recopilar AdMob | Uso previsto |
| --- | --- | --- |
| Identificadores | Device ID / IDFA (u otros identificadores de la app) | Publicidad de terceros, analítica |
| Datos de uso | Advertising Data; Product Interaction | Publicidad de terceros, analítica |
| Ubicación | Coarse Location (derivada de la IP; la app no pide permiso de ubicación) | Publicidad de terceros, analítica |
| Datos de diagnóstico | Crash Data; Performance Data; Other Diagnostic Data | Publicidad de terceros, analítica |

Notas importantes para responder:

- Marca **Data Used to Track You** si el SDK declara Device ID con tracking
  (Apple lo exige para el seguimiento publicitario). La app
  ya solicita ATT antes de inicializar anuncios mediante
  `ATTrackingManager.requestTrackingAuthorization` (implementado en
  `ios/Runner/AppDelegate.swift` y en `AdMobService`); si el usuario rechaza,
  no se envía el IDFA.
- Confirma las respuestas con el **Privacy Report** que genera Xcode al archivar
  la app (Product → Archive → Generate Privacy Report): ahí verás exactamente
  qué declaran el SDK de Google Mobile Ads y el resto de plugins.
- **Firebase Analytics (Google Analytics for Firebase):** la app incluye ahora
  este SDK (proyecto Firebase `tripply-a2d49`) para medir uso y rendimiento de
  anuncios (eventos automáticos y `ad_impression` / `ad_click` del SDK de
  Mobile Ads). Debe reflejarse en App Privacy: identificadores/Device ID,
  Product Interaction / Advertising Data, Coarse Location (IP) y datos de
  diagnóstico/rendimiento que declare el Privacy Report; revisa también que el
  SDK de Firebase Analytics aparezca en el informe de privacidad de Xcode.
- No declares fotos, viajes, Cronología, música local como recopilados por el
  desarrollador: no salen del dispositivo.
- Compras: el pago y los datos de compra los gestiona Apple; la app solo
  consulta sus derechos de compra en StoreKit. No recopilamos datos de pago.
- Si en el futuro añades crash reporting, más analítica o servidores propios,
  la etiqueta y la política deben actualizarse.

## 3. App Tracking Transparency (ATT)

- `NSUserTrackingUsageDescription` está en `ios/Runner/Info.plist` y en los
  `InfoPlist.strings` de es, en, pt, fr y de.
- La app pide autorización ATT después de mostrar el formulario de consentimiento
  UMP (cuando corresponde) y antes de inicializar el SDK de anuncios.
- Debe probarse en un **dispositivo físico** (el diálogo ATT no se muestra
  igual en simulador). Si el usuario deniega o la app no puede pedirlo, los
  anuncios deben funcionar sin IDFA.
- En la nota de revisión indica que la app usa ATT para publicidad y que el
  usuario puede rechazarlo sin perder funcionalidad.
- En iOS, los banners y anuncios recompensados solicitan publicidad no
  personalizada. Comprueba «¿Por qué este anuncio?» y «Denunciar anuncio»
  debajo de los banners y en Legal y privacidad. El correo se prepara con
  el identificador de respuesta disponible y el usuario confirma el envío.
  Verifica los controles tras cerrar un anuncio recompensado, el copiado
  sin cliente de correo y los datos de segmentación accesibles en la app.

## 4. Compras integradas

- Producto no consumible: `tripply_remove_watermark`.
- Precio de referencia: **1,99 €** en España (App Store Connect gestiona los
  precios por territorio; la app muestra el precio localizado que devuelve la
  tienda).
- Rellenar en App Store Connect los datos del producto (precio, revisión,
  captura de revisión) y enviarlo junto con la versión.
- La app implementa compra y **restaurar compras** (StoreKit 2 requiere iOS 15 o
  posterior; el proyecto soporta iOS 13, pero la compra avisa si el sistema no
  la soporta). Prueba con el entorno Sandbox / StoreKit Testing.
- Antes de publicar: activar los acuerdos de apps de pago, banca e impuestos en
  App Store Connect.

## 5. Clasificación por edad (2026)

- Apple sustituyó las categorías 4+/9+/12+/17+ por **4+, 9+, 13+, 16+ y 18+**.
- Completa el cuestionario de App Store Connect; incluye las preguntas nuevas
  sobre capacidades sociales (obligatorias desde septiembre de 2026) y las de
  ubicación compartida y citas (obligatorias antes del 12 de enero de 2027).
- La app no tiene red social, chat, contenido generado por usuarios ni acceso
  web libre; los vídeos se comparten fuera de la app mediante el selector del
  sistema. Responde con precisión; la calificación final la calcula Apple.

## 6. Privacidad de la app y manifiesto de privacidad

- El SDK de Google Mobile Ads (versión 11.2.0 o superior) incluye su propio
  `PrivacyInfo.xcprivacy`; los plugins de Flutter también pueden incluir el
  suyo. Genera el Privacy Report de Xcode tras archivar y revisa que no haya
  APIs sin declarar.
- Si Xcode/App Store Connect devuelve un error `ITMS-91053` o similar por APIs
  de motivo obligatorio (por ejemplo `UserDefaults` o sellos de tiempo de
  archivos), añade `ios/Runner/PrivacyInfo.xcprivacy` al target Runner con las
  declaraciones que falten y vuelve a archivar.
- `ITSAppUsesNonExemptEncryption` está configurado a `false` en `Info.plist`
  porque la app solo usa cifrado estándar del sistema/HTTPS. Si en el futuro
  añades cifrado propio, actualiza esta clave y la declaración de exportación.

## 7. Contenido y revisión

- **Cuentas / eliminación de cuenta:** no existen cuentas ni inicio de sesión,
  por lo que no aplica la guía 5.1.1(v). Indícalo en las notas de revisión.
- **Acceso de revisores:** no hay login; todas las funciones están disponibles
  sin cuenta. Explica que se puede crear un viaje manualmente si no se conceden
  permisos de fotos y que la app no requiere ubicación del dispositivo.
- **Notas de revisión recomendadas:** incluye que la app procesa fotos en el
  dispositivo, que usa AdMob con UMP/ATT, que la compra es no consumible y se
  restaura, y que los enlaces legales están en Inicio → Legal y privacidad.
- **Contenido de ejemplo:** si el revisor no tiene fotos de viaje, indicar cómo
  crear un viaje manual y probar la edición y exportación.
- **Derechos de contenido:** la app usa mapas de Natural Earth (dominio
  público) y fuentes OFL. En iOS, el usuario puede elegir un archivo de audio
  del dispositivo para la simulación y el vídeo. El selector muestra un aviso
  sobre los derechos de autor.
- **Publicidad:** declarar que la app contiene anuncios en la ficha (App Store
  Connect no tiene un campo separado como Play, pero debe figurar en la
  descripción y en la política).
- **Soporte:** la URL de soporte debe estar activa y mostrar el correo
  pibardoslabs@gmail.com; ya está en la página de aviso legal y soporte.

## 8. Requisitos de la UE (DSA) y otros

- **Trader status:** desde el 17 de febrero de 2025, las apps distribuidas en la
  UE deben tener verificada la condición de trader en App Store Connect. Si eres
  trader, Apple mostrará tu nombre, dirección, teléfono y correo. Prepara esos
  datos en App Store Connect; el aviso legal de la web no incluye NIF/CIF ni
  domicilio mientras Pibardos Labs no sea una sociedad.
- **Desarrollador:** cuenta de Apple Developer Program de Pibardos Labs. El
  bundle identifier ya está configurado como `com.pibardoslabs.tripply` (y
  `com.pibardoslabs.tripply.RunnerTests` para los tests). La firma y los perfiles de
  distribución se configurarán en Xcode más adelante.
- **Revisión de la app:** adjunta notas claras y, si es posible, un vídeo o
  instrucciones para reproducir la generación de un Wrapped.
- **Compatibilidad:** StoreKit 2 requiere iOS 15 o posterior para la compra;
  si decides subir el mínimo de iOS, actualiza la ficha y el proyecto.
- **Versión de Xcode/SDK:** usa la versión de Xcode y SDK exigida por Apple en
  el momento de enviar (Apple rechaza builds con SDK obsoletos).

## 9. Antes de pulsar «Enviar a revisión»

- [ ] Web publicada con las páginas legales y las URLs respondiendo `200`.
- [ ] Identificador `com.pibardoslabs.tripply` confirmado en Xcode y App Store
      Connect.
- [ ] Firma y perfiles de distribución configurados en Xcode cuando toque.
- [ ] Producto `tripply_remove_watermark` creado y en revisión con la app.
- [ ] Acuerdos de pago, banca e impuestos activos en App Store Connect.
- [ ] App Privacy y Privacy Report revisados (incluido Firebase Analytics y
      AdMob); ATT probado en dispositivo real.
- [ ] AdMob vinculado a Firebase (`tripply-a2d49`), modo de consentimiento
      activado y eventos de anuncios comprobados en Firebase DebugView.
- [ ] Clasificación de edad completada (incluidas preguntas de 2026).
- [ ] Trader status verificado en App Store Connect.
- [ ] Notas de revisión y URL de soporte listas.
