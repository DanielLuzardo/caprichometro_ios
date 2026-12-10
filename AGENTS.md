# AGENTS.md — Caprichómetro iOS

## Instrucciones de referencia

Antes de trabajar, lee las instrucciones compartidas y las de la plataforma:

- [Acuerdos comunes](shared-docs/agent-guides/common.md)
- [Guía de iOS](shared-docs/agent-guides/ios.md)
- [Contrato de Firebase](shared-docs/architecture/firebase-data-contract.md), si el cambio toca datos persistidos o lecturas/escrituras compartidas.
- [Flujo de Git](shared-docs/development/git-workflow.md), si el cambio toca ramas, commits o el submódulo.

Para modificar documentación dentro de `shared-docs/`, consulta también [sus instrucciones](shared-docs/AGENTS.md). La revisión fijada del submódulo es intencional: actualizarla requiere revisar el contenido nuevo y guardar el cambio de gitlink en este repo.

## Mapa del repo

`Caprichometro.xcodeproj` está en la raíz. El código de la app se organiza así:

- `Caprichometro/Domain/`: modelos, reglas de dominio y protocolos; no depende de Firebase ni de SwiftUI.
- `Caprichometro/Application/`: casos de uso y coordinación de operaciones mediante protocolos del dominio.
- `Caprichometro/Infrastructure/`: adaptadores de Firebase, ubicación y notificaciones; composición, arranque y presentación SwiftUI/ViewModels.
- `CaprichometroTests/`: pruebas unitarias y de integración aisladas con dobles, salvo las pruebas que usan expresamente el emulador.
- `CaprichometroAccessibilityUITests/`: auditorías de interfaz y benchmarks de arranque y desplazamiento.

Mantén los cambios en la plataforma solicitada. Para cambios de datos compartidos, comprueba el contrato y el cliente Android para evitar incompatibilidades; no modifiques el repo Android salvo que la petición también lo autorice.

## Implementación

- Conserva las capas, protocolos e inyección de dependencias existentes. Mantén Firebase fuera de Domain y deja las consultas concretas en los adaptadores de Infrastructure.
- En SwiftUI, conserva el ciclo de vida de `CaprichometroApp`, `AppDelegate` y la composición actual. No añadas dependencias, carpetas de proyecto o cambios de configuración que no hagan falta para la tarea.
- Comprueba el código actual antes de declarar una función terminada; las guías describen el estado y los contratos, pero no sustituyen la implementación.
- Usa datos de prueba deterministas. Evita red real y Firebase en unit tests; para integración, utiliza únicamente el emulador configurado por el proyecto.
- Si añades un archivo de prueba, comprueba que Xcode lo incluya en el target correcto. El proyecto usa grupos sincronizados; no edites `project.pbxproj` para añadir archivos salvo que sea necesario.
- Respeta los identificadores persistidos y el contrato de Firestore. No cambies reglas, datos reales ni servicios desplegados dentro de una tarea de cliente sin autorización expresa.

## Pruebas y CI

El esquema `Caprichometro` ejecuta XCTest. La CI de `.github/workflows/ios-ci.yml` se ejecuta en cada `push` y `pull_request` para `main` y `develop`, y también puede lanzarse manualmente. El flujo nocturno de integración y accesibilidad se retiró de `main` porque fallaba; no forma parte de la CI estable. El benchmark de interfaz usa el esquema `CaprichometroPerformance` y sus mediciones no equivalen automáticamente a las de Android.

Comando base para pruebas unitarias (elige un simulador instalado si el nombre o la versión difieren):

```bash
xcodebuild test \
  -project Caprichometro.xcodeproj \
  -scheme Caprichometro \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

Ejecuta solo las pruebas relacionadas cuando sea suficiente y la suite completa cuando el alcance lo requiera. Distingue compilación de ejecución: no afirmes que una prueba pasó si solo compilaste el target.

## Git y entrega

- Usa títulos de commit en inglés con el prefijo adecuado: `feat:`, `fix:`, `test:`, `chore:` o `docs:`. Los cambios solo de documentación y la actualización del puntero `shared-docs` usan `docs:`.
- Mantén cada commit enfocado. Revisa qué está staged antes de confirmar y no incluyas cambios ajenos ni contenido del stash.
- No publiques cambios ni hagas push salvo que el usuario lo pida expresamente.
- Al entregar, resume archivos, comportamiento, pruebas realmente ejecutadas y cualquier limitación que quede.
