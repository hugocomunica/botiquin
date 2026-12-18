<p align="center"><img src="docs/icon/icon-256.png" width="128" alt=""></p>

# Botiquín

[![Descargas](https://img.shields.io/github/downloads/hugocomunica/botiquin/total?label=descargas&color=30D158)](https://github.com/hugocomunica/botiquin/releases) [![Ko-fi](https://img.shields.io/badge/inv%C3%ADtame%20a%20un%20caf%C3%A9-Ko--fi-FF5E5B?logo=kofi&logoColor=white)](https://ko-fi.com/hugocomunica)

![Botiquín](docs/hero-es.png)

**Revisa, entiende y arregla tu Mac, sin sustos.**
Botiquín revisa tu Mac nada más abrirlo y explica lo que encuentra en palabras sencillas. Solo mira: no limpia ni cambia nada si no pulsas tú el botón.

> **Beta (0.9).** Funciona, pero es nueva. Si ves algo raro, [avísanos de un fallo](https://github.com/hugocomunica/botiquin/issues). En inglés se llama *Medic for Mac* ([README in English](README.md)).

![Funciones](docs/features-es.png)

## Qué hace

| Sección | Qué te da |
|---|---|
| **Diagnóstico** | Seis revisiones de un vistazo (disco, espacio, velocidad, arranque, seguridad, copias), qué hacer con cada una, cuelgues del último mes y un informe que puedes copiar. |
| **Discos** | Salud leída del propio disco: vida restante, temperatura, horas encendido, datos escritos, errores. Prueba de velocidad de cada disco. |
| **Reparar** | Reparaciones seguras que no piden contraseña, explicadas antes de hacerlas. |
| **Liberar espacio** | Papelera, descargas antiguas, cachés y registros. Tú eliges qué se va, y todo pasa antes por la Papelera. |
| **Mantenimiento** | Time Machine, actualizaciones de macOS y un aviso semanal (apagado de serie). |
| **Primeros auxilios** | Guías paso a paso: modo seguro, recuperación de macOS, Utilidad de Discos y más, para el chip de tu Mac. |

![Claro y oscuro](docs/light-dark-es.png)

Claro u oscuro: sigue a tu Mac.

## Instalar

1. Descarga `Medic-0.9-beta.zip` desde [Releases](https://github.com/hugocomunica/botiquin/releases) y ábrelo.
2. Arrastra **Botiquín** (el archivo se llama `Botiquin.app`) a tu carpeta Aplicaciones.
3. La app aún no está firmada por Apple, así que la primera vez macOS no la dejará abrir. Para abrirla igualmente:
   - Intenta abrirla una vez, ve a **Ajustes del Sistema › Privacidad y seguridad**, baja y pulsa **Abrir igualmente**.
   - O en Terminal: `xattr -dr com.apple.quarantine /Applications/Botiquin.app`

Funciona en macOS 12 Monterey o posterior, en Apple silicon e Intel (app universal).

## Privacidad

Sin cuentas, sin analíticas, sin conexión a internet. Nada sale de tu Mac.

## Compilarla tú

Necesita las herramientas de línea de comandos de Xcode (`xcode-select --install`).

```sh
./build.sh
open Botiquin.app
```

## Apoyar

Botiquín es gratis. Si te ayuda, puedes [invitarme a un café en Ko-fi](https://ko-fi.com/hugocomunica). ¡Gracias!

## Licencia

MIT
