# Publicación de Tripply en Google Play y App Store

Este directorio reúne la información y listas de comprobación para publicar
Tripply en Google Play y en la App Store. No sustituye a la documentación
oficial de cada tienda ni asesoramiento legal, pero recoge lo necesario para
que la app, la web y el repositorio sean coherentes.

## Ficha del producto

| Campo | Valor |
| --- | --- |
| App | Tripply |
| Desarrollador / estudio | Pibardos Labs |
| Correo de contacto / soporte | pibardoslabs@gmail.com |
| Web | https://pedrojoseg1.github.io/Tripply/ |
| Repositorio | https://github.com/PedroJoseG1/Tripply |
| Producto de compra única | `tripply_remove_watermark` (no consumible) |
| Anuncios | Google AdMob: banners + anuncios recompensados |
| Analítica | Firebase Analytics (Google Analytics for Firebase), proyecto `tripply-a2d49`, para medir uso y rendimiento de anuncios |
| Cuentas | No existen cuentas ni inicio de sesión |
| Idiomas de la app | Español, inglés, portugués, francés y alemán |
| Moneda / precio de ejemplo | 1,99 € en España (precio localizado por la tienda) |

## URLs legales y de soporte

- **Política de privacidad (ES):** https://pedrojoseg1.github.io/Tripply/legal/privacidad.html
- **Privacy Policy (EN):** https://pedrojoseg1.github.io/Tripply/legal/privacy.html
- **Términos de uso (ES):** https://pedrojoseg1.github.io/Tripply/legal/terminos.html
- **Terms of Use (EN):** https://pedrojoseg1.github.io/Tripply/legal/terms.html
- **Aviso legal, sobre nosotros y soporte (ES):** https://pedrojoseg1.github.io/Tripply/legal/aviso-legal.html
- **Legal notice, about us and support (EN):** https://pedrojoseg1.github.io/Tripply/legal/legal-notice.html
- **Soporte (URL para App Store Connect):** https://pedrojoseg1.github.io/Tripply/legal/aviso-legal.html

La app incluye el acceso a estos enlaces en **Inicio → Legal y privacidad**.

## Bloqueantes que dependen de Pibardos Labs

Estos puntos no se pueden resolver solo con código y hay que completarlos antes
de enviar la app a revisión:

1. **Titular:** Pibardos Labs es el nombre de dos desarrolladores
   independientes, no una sociedad. El aviso legal ya los identifica así y da
   el correo de contacto; no publica NIF/CIF ni domicilio. Cuando las tiendas
   soliciten verificación de *trader* en la UE (DSA) o datos adicionales de la
   cuenta, completarlos en los procesos de Google Play Console y App Store
   Connect.
2. **Identificador definitivo de la app:** ya configurado como
   `com.pibardoslabs.tripply` en Android (`applicationId`/`namespace`) e iOS
   (`PRODUCT_BUNDLE_IDENTIFIER` y `RunnerTests`). Mantenerlo igual al registrar
   la app en ambas tiendas.
3. **Firma de release (pendiente para más adelante):**
   - Android: `android/app/build.gradle.kts` usa todavía la firma de debug para
     release. Hay que configurar el keystore de release fuera del repositorio
     (ver `README.md` y `android/key.properties.example`).
   - iOS: configurar el equipo de firma, certificados y perfiles en Xcode/App
     Store Connect.
4. **Cuentas de desarrollador:** cuenta de Google Play Console y de Apple
   Developer Program de Pibardos Labs, con correo `pibardoslabs@gmail.com` o el
   que se decida.
5. **Estado de *trader* (DSA) en la UE:** declarar y verificar la condición de
   trader en Google Play Console (obligatorio para cuentas activas; fecha límite
   publicada: 1 de febrero de 2027) y en App Store Connect (necesario para
   distribuir en la UE desde el 17 de febrero de 2025). Google y Apple aplican
   sus propios procesos de verificación.
6. **app-ads.txt en la raíz del dominio:** AdMob busca
   `https://<dominio-del-desarrollador>/app-ads.txt`. El archivo existe en
   `site/app-ads.txt`, pero la web está publicada en la ruta de proyecto
   `https://pedrojoseg1.github.io/Tripply/`, no en la raíz del dominio
   `pedrojoseg1.github.io`. Para que AdMob lo valide hay que:
   - publicar `app-ads.txt` en la raíz de un dominio propio (por ejemplo
     `https://pibardoslabs.com/app-ads.txt`), o
   - crear el repositorio de usuario `PedroJoseG1/PedroJoseG1.github.io` con
     `app-ads.txt`, o
   - usar un alojamiento alternativo admitido por AdMob (Firebase Hosting).
   Después hay que indicar ese dominio como sitio web del desarrollador en
   Google Play y App Store. Tarda al menos 24 h en rastrearse.
7. **Acceso de revisores:** la app no tiene login; en las notas de revisión
   indicar que todas las funciones están disponibles sin cuenta y que la
   privacidad se explica en la app y en la web.
8. **Contenido de ejemplo para revisión:** las fotos de la galería del revisor
   pueden no tener viajes; indicar que se puede crear un viaje manualmente y
   que la app no requiere permisos para probar la edición manual.

## Antes de enviar (ambas tiendas)

- [ ] Publicar la web con las páginas legales y comprobar que las URLs
      responden `200` sin iniciar sesión.
- [ ] Confirmar que el identificador `com.pibardoslabs.tripply` coincide en
      Android, iOS y las fichas de las tiendas.
- [ ] Completar en las tiendas los datos de verificación de la cuenta o de
      *trader* que soliciten (sin NIF/CIF en la web mientras no haya sociedad).
- [ ] Configurar firma de release Android e iOS cuando se decida publicar.
- [ ] Verificar que el producto `tripply_remove_watermark` está activo en Play
      Console y App Store Connect con el mismo identificador.
- [ ] Configurar los bloques de anuncios de producción de AdMob (banner y
      recompensado) para Android e iOS mediante `--dart-define` o valores por
      defecto.
- [ ] Configurar los mensajes de privacidad de AdMob (UMP) y publicar los
      formularios correspondientes.
- [ ] Vincular las apps de AdMob (Android e iOS) al proyecto Firebase
      `tripply-a2d49`, activar las métricas de usuario y activar el modo de
      consentimiento (Consent Mode) en AdMob.
- [ ] En Firebase Console, comprobar que el proyecto tiene Google Analytics
      habilitado y que los eventos `ad_impression` / `ad_click` aparecen tras
      probar la app.
- [ ] Probar en dispositivos reales: permiso de fotos, ATT en iOS, compra y
      restauración, anuncio recompensado, exportación de vídeo y enlaces
      legales.
- [ ] Rellenar Data safety (Google Play) y App Privacy (App Store) siguiendo
      `docs/store/google-play.md` y `docs/store/app-store.md`.
- [ ] Completar la clasificación de edad/contenido y declarar que la app no
      está dirigida a menores.
- [ ] Revisar que la web, la app y las tiendas muestran el mismo nombre
      (Tripply) y desarrollador (Pibardos Labs).

## Documentos relacionados

- [Google Play](google-play.md)
- [App Store](app-store.md)
- [Textos legales](../legal/README.md)
