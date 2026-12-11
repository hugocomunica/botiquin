# Handoff — Botiquín (2026-12-11)

**1. Objetivo.** App de mantenimiento para Mac (SwiftUI, macOS 12+), solo lectura salvo que Hugo apruebe algo. Repo privado: https://github.com/hugocomunica/botiquin

**2. Dónde nos quedamos.** Hechas: Diagnóstico (6 comprobaciones + botón "Copiar informe") y Discos (cada disco físico, conexión, salud SMART de macOS, SMART NVMe propio con vida restante/temperatura/horas/escrito/errores, volúmenes con espacio, historial diario local, aviso "revisa el cable o la caja", grupo "En red"). Liberar espacio (primera versión, solo mide: Papelera, descargas >90 días, cachés, registros, copias de iPhone, restos de Xcode, instantáneas de Time Machine, archivos ≥1 GB fuera de Librería; botones de borrar deshabilitados "Próximamente"). Reparar, Mantenimiento y Primeros auxilios siguen como "en construcción".

**3. Archivos.** `Sources/Botiquin/Disks.swift`, `Space.swift`, `SMART.swift`, `Report.swift`, `Checks.swift`, `Shell.swift`, `DiagnosisView.swift`, `Sources/CSMART/include/CSMART.h`, `Resources/*/Localizable.strings`, `THIRD-PARTY-LICENSES.md`.

**4. Qué ha cambiado.** Seguridad distingue "desactivado" de "no se pudo comprobar". Lector SMART NVMe adaptado de Stats (MIT). Historial en `~/Library/Application Support/Botiquin/disk-history.json` (guarda números de serie solo en local).

**5. Qué no funcionó y por qué.**
- `@State` no compila con estas Command Line Tools (en el SDK nuevo es una macro y falta el plugin `SwiftUIMacros`). Usar `@Published` en el `Model` o `@StateObject`.
- Una propiedad llamada `internal` no compila (palabra reservada): se llama `isInternal`.
- `git push` normal no tiene credenciales: usar `git -c credential.helper= -c credential.helper='!gh auth git-credential' push`.
- `promiseutil` (CLI de Promise en /usr/local/bin) no devuelve nada sin root; la salud de los discos de la Pegasus solo se ve en Promise Utility (web en 127.0.0.1:8080, JSON-RPC con sesión).
- `screencapture` no tiene permiso de grabación de pantalla; las capturas se hacen con la herramienta de control de apps.
- La Pegasus tarda ~1 min tras conectarse en presentar sus discos a macOS.

**6. Siguiente paso.** Activar el borrado en Liberar espacio (siempre a la Papelera, con confirmación), empezando por cachés (17 GB en el Mac de Hugo). Ojo: en su carpeta solo hay ~100 GB; el resto de los 232 GB usados son sistema y apps. Pendiente que Hugo lance Media Patrol en la Pegasus una noche.
