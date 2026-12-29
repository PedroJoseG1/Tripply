"""Genera las páginas legales estáticas de site/legal a partir de docs/legal.

Uso:
    python tool/build_legal_pages.py

Las fuentes en Markdown viven en docs/legal/{es,en}/ y se publican también en
GitHub. Los HTML generados se sirven en GitHub Pages y son los que enlaza la
app. No edites los HTML de site/legal a mano: cambia el Markdown y vuelve a
ejecutar este script.
"""

from __future__ import annotations

from pathlib import Path
from string import Template

try:
    import mistune
except ImportError as error:  # pragma: no cover - mensaje de ayuda
    raise SystemExit("Instala mistune con: python -m pip install mistune") from error

ROOT = Path(__file__).resolve().parent.parent
SOURCE_DIR = ROOT / "docs" / "legal"
OUTPUT_DIR = ROOT / "site" / "legal"
SITE_URL = "https://pedrojoseg1.github.io/Tripply"

PAGES = [
    {
        "lang": "es",
        "source": "es/privacidad.md",
        "output": "privacidad.html",
        "title": "Política de privacidad",
        "description": (
            "Política de privacidad de Tripply, la app de Pibardos Labs: "
            "tus fotos y viajes se procesan en el dispositivo, con información "
            "clara sobre anuncios, compras y tus derechos."
        ),
    },
    {
        "lang": "en",
        "source": "en/privacy.md",
        "output": "privacy.html",
        "title": "Privacy Policy",
        "description": (
            "Tripply privacy policy by Pibardos Labs: your photos and trips are "
            "processed on your device, with clear information about ads, "
            "purchases and your rights."
        ),
    },
    {
        "lang": "es",
        "source": "es/terminos.md",
        "output": "terminos.html",
        "title": "Términos de uso",
        "description": (
            "Términos de uso de Tripply: licencia, contenido del usuario, "
            "anuncios, compra única para quitar la marca de agua y contacto."
        ),
    },
    {
        "lang": "en",
        "source": "en/terms.md",
        "output": "terms.html",
        "title": "Terms of Use",
        "description": (
            "Tripply terms of use: licence, user content, ads, one-time "
            "watermark purchase and contact."
        ),
    },
    {
        "lang": "es",
        "source": "es/aviso-legal.md",
        "output": "aviso-legal.html",
        "title": "Aviso legal, sobre nosotros y contacto",
        "description": (
            "Aviso legal de Pibardos Labs, información sobre el estudio detrás "
            "de Tripply y soporte de la app."
        ),
    },
    {
        "lang": "en",
        "source": "en/legal-notice.md",
        "output": "legal-notice.html",
        "title": "Legal notice, about us and contact",
        "description": (
            "Pibardos Labs legal notice, information about the studio behind "
            "Tripply and app support."
        ),
    },
]

CHROME = {
    "es": {
        "skip": "Saltar al contenido",
        "nav_label": "Navegación principal",
        "features": "Funciones",
        "how": "Cómo funciona",
        "download": "Descargar",
        "theme_light": "Cambiar a modo oscuro",
        "theme_dark": "Cambiar a modo claro",
        "breadcrumb": "Inicio",
        "tagline": "Hecho para viajeros que quieren recordar cada destino.",
        "privacy": "Privacidad",
        "terms": "Términos",
        "legal": "Aviso legal",
        "contact": "Contacto",
        "back": "Volver a la web",
    },
    "en": {
        "skip": "Skip to content",
        "nav_label": "Main navigation",
        "features": "Features",
        "how": "How it works",
        "download": "Download",
        "theme_light": "Switch to dark mode",
        "theme_dark": "Switch to light mode",
        "breadcrumb": "Home",
        "tagline": "Made for travellers who want to remember every destination.",
        "privacy": "Privacy",
        "terms": "Terms",
        "legal": "Legal notice",
        "contact": "Contact",
        "back": "Back to website",
    },
}

TEMPLATE = Template(
    """<!doctype html>
<html lang="$lang" data-theme="light">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>$title — Tripply</title>
    <meta name="description" content="$description" />
    <meta name="author" content="Pibardos Labs" />
    <meta name="color-scheme" content="light dark" />
    <meta name="theme-color" content="#f2eee3" />
    <script>
      (function () {
        var theme = "light";
        try {
          var saved = localStorage.getItem("tripply-theme");
          if (saved === "dark" || saved === "light") {
            theme = saved;
          } else if (
            window.matchMedia &&
            window.matchMedia("(prefers-color-scheme: dark)").matches
          ) {
            theme = "dark";
          }
        } catch (error) {}
        document.documentElement.dataset.theme = theme;
        var colorMeta = document.querySelector('meta[name="theme-color"]');
        if (colorMeta) {
          colorMeta.setAttribute(
            "content",
            theme === "dark" ? "#0b0c10" : "#f2eee3"
          );
        }
      })();
    </script>
    <link rel="icon" type="image/png" href="../assets/img/app-icon.png" />
    <link rel="stylesheet" href="../styles.css" />
  </head>
  <body>
    <a class="skip-link" href="#contenido">$skip</a>

    <header class="site-header">
      <div class="header-inner">
        <a class="brand" href="../index.html#inicio" aria-label="Tripply, $breadcrumb">
          <img
            src="../assets/img/app-icon.png"
            alt=""
            width="40"
            height="40"
          />
          <span>Tripply</span>
        </a>
        <nav class="nav" aria-label="$nav_label">
          <a class="nav-link" href="../index.html#funciones">$features</a>
          <a class="nav-link" href="../index.html#como-funciona">$how</a>
          <button
            class="theme-toggle"
            id="theme-toggle"
            type="button"
            aria-label="$theme_light"
            aria-pressed="false"
            title="$theme_light"
          >
            <svg
              class="icon-moon"
              viewBox="0 0 24 24"
              fill="none"
              stroke="currentColor"
              stroke-width="2"
              stroke-linecap="round"
              stroke-linejoin="round"
              aria-hidden="true"
            >
              <path d="M20.6 14.6A8.6 8.6 0 0 1 9.4 3.4 8.6 8.6 0 1 0 20.6 14.6Z" />
            </svg>
            <svg
              class="icon-sun"
              viewBox="0 0 24 24"
              fill="none"
              stroke="currentColor"
              stroke-width="2"
              stroke-linecap="round"
              stroke-linejoin="round"
              aria-hidden="true"
            >
              <circle cx="12" cy="12" r="4" />
              <path d="M12 2v2" />
              <path d="M12 20v2" />
              <path d="m4.9 4.9 1.4 1.4" />
              <path d="m17.7 17.7 1.4 1.4" />
              <path d="M2 12h2" />
              <path d="M20 12h2" />
              <path d="m4.9 19.1 1.4-1.4" />
              <path d="m17.7 6.3 1.4-1.4" />
            </svg>
          </button>
          <a class="nav-cta" href="../index.html#descargar">$download</a>
        </nav>
      </div>
    </header>

    <main id="contenido" class="legal-page">
      <nav class="legal-breadcrumb" aria-label="Breadcrumb">
        <a href="../index.html">$breadcrumb</a> / <span>$title</span>
      </nav>
      <article class="legal-content">
$content
      </article>
    </main>

    <footer class="site-footer">
      <div class="footer-inner">
        <div class="brand footer-brand">
          <img
            src="../assets/img/app-icon.png"
            alt=""
            width="32"
            height="32"
          />
          <span>Tripply</span>
        </div>
        <p>
          $tagline
          <span class="footer-studio">
            <img
              class="studio-avatar"
              src="../assets/img/pibardos-labs.png"
              alt=""
              width="24"
              height="24"
            />
            © 2026 Pibardos Labs
          </span>
        </p>
        <nav class="footer-links" aria-label="$legal">
          <a class="footer-link" href="$privacy_href">$privacy</a>
          <a class="footer-link" href="$terms_href">$terms</a>
          <a class="footer-link" href="$legal_href">$legal</a>
          <a class="footer-link" href="mailto:pibardoslabs@gmail.com">$contact</a>
          <a
            class="footer-link"
            href="https://ko-fi.com/pibardoslabs"
            target="_blank"
            rel="noopener"
          >
            Ko-fi
          </a>
          <a
            class="footer-link"
            href="https://github.com/PedroJoseG1/Tripply"
            target="_blank"
            rel="noopener"
          >
            GitHub
          </a>
          <a
            class="footer-link"
            href="https://josemanuelluque.github.io/PibardosLabsWebsite/"
            target="_blank"
            rel="noopener"
          >
            Pibardos Labs
          </a>
        </nav>
      </div>
    </footer>

    <script>
      (function () {
        var root = document.documentElement;
        var toggle = document.getElementById("theme-toggle");
        var colorMeta = document.querySelector('meta[name="theme-color"]');
        var systemDark = window.matchMedia("(prefers-color-scheme: dark)");
        var storageKey = "tripply-theme";

        function readSavedTheme() {
          try {
            var value = localStorage.getItem(storageKey);
            return value === "dark" || value === "light" ? value : null;
          } catch (error) {
            return null;
          }
        }

        function applyTheme(theme) {
          root.dataset.theme = theme;
          if (colorMeta) {
            colorMeta.setAttribute(
              "content",
              theme === "dark" ? "#0b0c10" : "#f2eee3"
            );
          }
          if (toggle) {
            var isDark = theme === "dark";
            var label = isDark ? "$theme_dark" : "$theme_light";
            toggle.setAttribute("aria-label", label);
            toggle.setAttribute("title", label);
            toggle.setAttribute("aria-pressed", String(isDark));
          }
        }

        applyTheme(root.dataset.theme === "dark" ? "dark" : "light");

        if (toggle) {
          toggle.addEventListener("click", function () {
            var next = root.dataset.theme === "dark" ? "light" : "dark";
            applyTheme(next);
            try {
              localStorage.setItem(storageKey, next);
            } catch (error) {}
          });
        }

        if (systemDark && typeof systemDark.addEventListener === "function") {
          systemDark.addEventListener("change", function (event) {
            if (!readSavedTheme()) {
              applyTheme(event.matches ? "dark" : "light");
            }
          });
        }
      })();
    </script>
  </body>
</html>
"""
)

HREFS = {
    "es": {
        "privacy_href": "privacidad.html",
        "terms_href": "terminos.html",
        "legal_href": "aviso-legal.html",
    },
    "en": {
        "privacy_href": "privacy.html",
        "terms_href": "terms.html",
        "legal_href": "legal-notice.html",
    },
}

markdown = mistune.create_markdown(escape=False, plugins=["strikethrough"])


def build() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    for page in PAGES:
        source = SOURCE_DIR / page["source"]
        if not source.exists():
            raise SystemExit(f"No existe el Markdown de origen: {source}")
        content = markdown(source.read_text(encoding="utf-8")).rstrip()
        chrome = {**CHROME[page["lang"]], **HREFS[page["lang"]]}
        html = TEMPLATE.substitute(
            **page,
            **chrome,
            content=content,
        )
        destination = OUTPUT_DIR / page["output"]
        destination.write_text(html, encoding="utf-8", newline="\n")
        print(f"Generado {destination.relative_to(ROOT)}")


if __name__ == "__main__":
    build()
