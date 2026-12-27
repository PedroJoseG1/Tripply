# Documentos legales de Tripply

Este directorio contiene las fuentes en Markdown de los textos legales de la
app Tripply y del sitio web. Las páginas públicas se generan en `site/legal/`
con:

```sh
python tool/build_legal_pages.py
```

No edites los HTML de `site/legal/` a mano: cambia el Markdown y vuelve a
ejecutar el generador.

## Páginas públicas

| Documento | Español | English |
| --- | --- | --- |
| Política de privacidad | https://pedrojoseg1.github.io/Tripply/legal/privacidad.html | https://pedrojoseg1.github.io/Tripply/legal/privacy.html |
| Términos de uso | https://pedrojoseg1.github.io/Tripply/legal/terminos.html | https://pedrojoseg1.github.io/Tripply/legal/terms.html |
| Aviso legal, sobre nosotros y soporte | https://pedrojoseg1.github.io/Tripply/legal/aviso-legal.html | https://pedrojoseg1.github.io/Tripply/legal/legal-notice.html |

Las direcciones anteriores son también las que utiliza la app en
`lib/legal/legal_links.dart`. Si el sitio cambia de dominio, actualiza
`LegalLinks.siteBase` y el valor de `SITE_URL` en el generador, además de las
URLs absolutas que aparecen en los propios documentos.

## Datos de contacto

- **Titular:** Pibardos Labs
- **Correo:** pibardoslabs@gmail.com
- **Web:** https://pedrojoseg1.github.io/Tripply/
- **Repositorio:** https://github.com/PedroJoseG1/Tripply

## Pendiente antes de publicar (no olvidar)

1. **Datos fiscales y domicilio del titular:** el aviso legal indica que están
   pendientes. Para cumplir el artículo 10 de la LSSI-CE hay que añadir la
   denominación o nombre completo, NIF/CIF y domicilio. Estos datos también son
   necesarios para la verificación de *trader* de la UE (DSA) en Google Play y
   App Store. Una vez disponibles, edita
   `docs/legal/es/aviso-legal.md` y `docs/legal/en/legal-notice.md`, ejecuta el
   generador y vuelve a publicar la web.
2. **Revisión legal:** estos documentos son una base detallada y adaptada al
   funcionamiento real de la app, pero conviene que un asesor legal los revise
   antes de la publicación comercial, especialmente si Pibardos Labs se
   constituye como sociedad o si cambian los servicios utilizados.
3. **Fecha de actualización:** al modificar los textos, actualiza la fecha de
   «Última actualización» / «Last updated» en los Markdown.
4. **Coherencia con las tiendas:** mantén las respuestas de Data safety (Google
   Play) y App Privacy (App Store) alineadas con la política de privacidad.
   Consulta `docs/store/google-play.md` y `docs/store/app-store.md`.

## Contenido de los documentos

- **Privacidad:** responsable, tratamiento local de fotos y viajes, metadatos,
  geocodificación del sistema, iTunes Search API, AdMob y consentimiento
  (UMP/ATT), compras integradas, correo de soporte, web, bases jurídicas,
  destinatarios, transferencias internacionales, conservación, derechos y
  menores.
- **Términos de uso:** licencia de uso, propiedad intelectual, contenido del
  usuario, estimaciones de mapas, música, anuncios, compra única para quitar la
  marca de agua, uso aceptable, disponibilidad, garantías, responsabilidad, ley
  aplicable y consumo.
- **Aviso legal:** identificación del titular, propiedad intelectual, enlaces,
  responsabilidad, ley aplicable, sección «Sobre Pibardos Labs» y soporte con
  preguntas frecuentes.

© 2026 Pibardos Labs.
