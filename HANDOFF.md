# Handoff — Botiquín (2026-12-11)

**1. Objetivo.** App de mantenimiento para Mac (SwiftUI, macOS 12+), solo lectura salvo que Hugo apruebe algo. Repo privado: https://github.com/hugocomunica/botiquin

**2. Dónde nos quedamos.** Hechas: Diagnóstico (6 comprobaciones + botón "Copiar informe") y Discos (cada disco físico, conexión, salud SMART de macOS, SMART NVMe propio con vida restante/temperatura/horas/escrito/errores, volúmenes con espacio, historial diario local, aviso "revisa el cable o la caja", grupo "En red"). Liberar espacio (primera versión, solo mide: Papelera, descargas >90 días, cachés, registros, copias de iPhone, restos de Xcode, instantáneas de Time Machine, archivos ≥1 GB fuera de Librería; Papelera y descargas aún "Próximamente"). **Limpiar cachés y registros** ya funciona: "Elegir y limpiar" lista las carpetas de ~/Library/Caches o ~/Library/Logs con casillas; nunca ofrece enlaces ni las de macOS (com.apple.*, también con punto delante); las apps abiertas salen sin marcar; pide confirmación y usa `trashItem` (Papelera, nunca borrado). Probado solo con una Library falsa; las cachés reales de Hugo no se han tocado: el botón lo pulsa él. Reparar, Mantenimiento y Primeros auxilios siguen como "en construcción".

**3. Archivos.** `Sources/Botiquin/Disks.swift`, `Space.swift`, `Cleaner.swift`, `SMART.swift`, `Report.swift`, `Checks.swift`, `Shell.swift`, `DiagnosisView.swift`, `Sources/CSMART/include/CSMART.h`, `Resources/*/Localizable.strings`, `THIRD-PARTY-LICENSES.md`.

**4. Qué ha cambiado.** Seguridad distingue "desactivado" de "no se pudo comprobar". Lector SMART NVMe adaptado de Stats (MIT). Historial en `~/Library/Application Support/Botiquin/disk-history.json` (guarda números de serie solo en local). Cada limpieza se apunta en `~/Library/Application Support/Botiquin/actions.log`. Para probar sin tocar nada real: `BOTIQUIN_TEST_ROOT=/ruta/falsa Botiquin.app/Contents/MacOS/Botiquin` (esa ruta hace de Library, con subcarpetas Caches y Logs; el registro marca "[test]").

**5. Qué no funcionó y por qué.**
- `@State` no compila con estas Command Line Tools (en el SDK nuevo es una macro y falta el plugin `SwiftUIMacros`). Usar `@Published` en el `Model` o `@StateObject`.
- Una propiedad llamada `internal` no compila (palabra reservada): se llama `isInternal`.
- `git push` normal no tiene credenciales: usar `git -c credential.helper= -c credential.helper='!gh auth git-credential' push`.
- `promiseutil` (CLI de Promise en /usr/local/bin) no devuelve nada sin root; la salud de los discos de la Pegasus solo se ve en Promise Utility (web en 127.0.0.1:8080, JSON-RPC con sesión).
- `screencapture` no tiene permiso de grabación de pantalla; las capturas se hacen con la herramienta de control de apps.
- Al pulsar un botón que abre un `NSAlert` con la herramienta de control de apps, el clic devuelve error `cannotComplete` (el diálogo es modal), pero el diálogo sí sale: buscarlo con app_list_windows.
- La Pegasus tarda ~1 min tras conectarse en presentar sus discos a macOS.

**6. Siguiente paso.** Que Hugo pruebe la limpieza de cachés (17 GB). Después: Papelera (vaciar, con confirmación) y descargas antiguas; luego Reparar/Mantenimiento. Ojo: en su carpeta solo hay ~100 GB; el resto de los 232 GB usados son sistema y apps. Pendiente que Hugo lance Media Patrol en la Pegasus una noche.
