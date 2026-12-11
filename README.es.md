# Botiquín

Un botiquín de primeros auxilios para tu Mac: revisa su salud nada más abrirlo y explica lo que encuentra en palabras sencillas.

> **Estado: prueba de concepto (0.1).** Solo funciona la sección Diagnóstico. Las demás están diseñadas pero aún no programadas.

## Qué revisa (solo lectura, nada sale de tu Mac)

| Área | Cómo |
|---|---|
| Salud del disco | Estado SMART que da macOS (`diskutil info`) |
| Espacio libre | Espacio disponible en el disco de arranque |
| Batería | Capacidad y ciclos de carga (solo portátiles) |
| Velocidad | Presión de memoria y carga del procesador |
| Al encender | Agentes y servicios que no son de Apple |
| Seguridad | FileVault, cortafuegos, Gatekeeper, SIP y versión de XProtect |
| Copias | Time Machine: si está configurado y cuándo fue la última copia |

## Compilar

Necesita las herramientas de línea de comandos de Xcode (`xcode-select --install`). Funciona en macOS 12 o posterior, Apple silicon e Intel.

```sh
./build.sh
open Botiquin.app
```

## Privacidad

Sin cuentas, sin analíticas, sin conexión a internet. Todo pasa en tu Mac.

## Licencia

MIT
