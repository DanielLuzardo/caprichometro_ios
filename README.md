# Caprichómetro para iOS

**Daniel Luzardo Martín** desarrolló la aplicación completa de iOS que contiene este repositorio.

Aplicación social para compartir caprichos de compra o planes y pedir opinión. Cada publicación recibe votos durante cinco minutos y después muestra el resultado y la decisión final de su autor.

## Autoría y reparto del trabajo

**Grupo de prácticas 14 · PAMN**

Cada uno desarrolló una aplicación completa. **Daniel Luzardo Martín se encargó de iOS** con Swift y SwiftUI, y **Adrián Robaina Mejías se encargó de Android** con Kotlin y Jetpack Compose. Cada uno implementó en su plataforma todas las pantallas, la lógica de la aplicación, la conexión con Firebase y las pruebas.

Muchas veces decidíamos juntos cómo implementar una funcionalidad. Después, uno de los dos la desarrollaba primero en su plataforma y el otro tomaba esa versión como referencia para reproducir su diseño y comportamiento con la mayor fidelidad posible. Según la funcionalidad, unas veces empezábamos por iOS y otras por Android.

Estas son las áreas en las que más se centró cada uno.

| Daniel Luzardo Martín · iOS | Adrián Robaina Mejías · Android |
|---|---|
| Registro, inicio de sesión y gestión de sesiones. | Creación y publicación de caprichos y selección de audiencia. |
| Búsqueda de usuarios, solicitudes de amistad y bloqueos. | Votaciones, rectificación del voto, veredictos y decisión final del autor. |
| Diseño de la interfaz y experiencia de usuario. | Perfil, recuerdos y estadísticas. |
| Comentarios y notificaciones de actividad. | Compresión de imágenes en WebP y gestión de la caché. |
| Navegación y ajustes en ambas apps para que las pantallas se vieran y funcionaran de forma parecida. | Optimización del arranque, las consultas a Firestore y la carga progresiva de publicaciones. |

**Trabajo compartido**

Juntos definimos la arquitectura hexagonal y el modelo de datos de Firebase. Acordamos cómo guardar y leer la información para que, por ejemplo, un capricho publicado desde Android se pudiera ver, comentar y votar desde iOS, y viceversa.

También revisamos la accesibilidad de ambas aplicaciones, preparamos pruebas automatizadas y mediciones de rendimiento, configuramos la integración continua y redactamos la documentación. Durante el desarrollo comparamos las dos versiones para detectar diferencias y corregirlas en cada plataforma.

## Funcionalidades

- Registro e inicio de sesión con correo o Google.
- Publicación de caprichos con foto opcional, categoría, precio y ubicación aproximada.
- Audiencia de amigos o General.
- Votaciones de cinco minutos, comentarios y resultados.
- Decisión final del autor, perfiles, solicitudes de amistad y notificaciones.

## Capturas

| Feed | Amigos | Crear capricho |
| --- | --- | --- |
| <img src="docs/screenshots/feed.jpg" alt="Feed de caprichos" width="220"> | <img src="docs/screenshots/friends.png" alt="Pantalla de amigos" width="220"> | <img src="docs/screenshots/create-caprice.png" alt="Crear un capricho" width="220"> |
| Votación en curso | Veredicto | Votantes |
| <img src="docs/screenshots/active-poll.jpg" alt="Capricho con votación en curso" width="220"> | <img src="docs/screenshots/verdict.jpg" alt="Veredicto de la votación cerrada" width="220"> | <img src="docs/screenshots/voters.jpg" alt="Personas que votaron" width="220"> |
| Recuerdos del perfil | Estadísticas del perfil | Resultado de la votación |
| <img src="docs/screenshots/profile-memories.jpg" alt="Recuerdos del perfil" width="220"> | <img src="docs/screenshots/profile-statistics.jpg" alt="Estadísticas del perfil" width="220"> | <img src="docs/screenshots/closed-result.png" alt="Detalle del resultado de la votación" width="220"> |

## Tecnologías y arquitectura

- **Plataforma:** iOS 27.0 o posterior.
- **Herramientas:** Xcode 27.2, Swift 6.4.2 (modo de lenguaje Swift 5) y SwiftUI.
- **Servicios y dependencias:** Firebase Apple SDK 13.1.1 (Authentication, Cloud Firestore y App Check) y Google Sign-In iOS 10.1.0. Swift Package Manager fija también las versiones transitivas en `Package.resolved`.
- **Arquitectura:** `Domain` contiene modelos y reglas; `Application`, casos de uso; `Infrastructure`, interfaz SwiftUI, ViewModels e integración con Firebase y servicios del sistema.

## Configuración y ejecución

### Requisitos

Mac con Xcode 27.2, acceso a Internet para resolver los paquetes y un simulador o dispositivo con iOS 27.0 o posterior.

### Servicios

1. Clona el repositorio y sus submódulos:

   ```sh
   git clone --recurse-submodules https://github.com/DanielLuzardo/caprichometro_ios.git
   cd caprichometro_ios
   ```

2. En Firebase, registra la app con el identificador `pamn2026.Caprichometro`, habilita los proveedores de Authentication que vayas a usar y configura Cloud Firestore y App Check.
3. Descarga el archivo `GoogleService-Info.plist` de tu proyecto Firebase, colócalo en `Caprichometro/` y añádelo al target de la app en Xcode. Configura el URL scheme de Google Sign-In con el valor `REVERSED_CLIENT_ID` del archivo.
4. Para ejecutar en desarrollo, registra en Firebase el token de depuración de App Check generado por la app. En producción, configura App Attest. No publiques el plist ni tokens de depuración.

### Compilar y ejecutar

Abre `Caprichometro.xcodeproj`, selecciona el esquema **Caprichometro** y un simulador o dispositivo compatible; después pulsa **Run** (⌘R). Para compilar desde Terminal:

```sh
xcodebuild -project Caprichometro.xcodeproj \
  -scheme Caprichometro \
  -destination 'generic/platform=iOS Simulator' build
```

## Documentación compartida

Toda la documentación común con Android (contrato de datos de Firebase, reglas de Firestore y decisiones técnicas) está centralizada en [`caprichometro_docs`](https://github.com/DanielLuzardo/caprichometro_docs/blob/main/README.md) (incorporado como submódulo en `shared-docs/`):

- [Contrato de datos de Firebase](https://github.com/DanielLuzardo/caprichometro_docs/blob/main/architecture/firebase-data-contract.md) y [Reglas de Firestore](https://github.com/DanielLuzardo/caprichometro_docs/blob/main/firebase/firestore.rules)
- [Servicios, librerías y licencias](https://github.com/DanielLuzardo/caprichometro_docs/blob/main/architecture/services-and-libraries.md)
- Integración continua en GitHub Actions: [`.github/workflows/ios-ci.yml`](.github/workflows/ios-ci.yml)

## Recursos y licencias

- **Firebase Apple SDK** y **Google Sign-In iOS SDK:** dependencias de terceros bajo Apache 2.0 ([Firebase](https://github.com/firebase/firebase-ios-sdk/blob/main/LICENSE), [Google Sign-In](https://github.com/google/GoogleSignIn-iOS/blob/main/LICENSE)).
- **Iconos:** SF Symbols de Apple y el recurso oficial de Google Sign-In; se usan según las [directrices de Apple](https://developer.apple.com/sf-symbols/) y las [directrices de marca de Google](https://developers.google.com/identity/branding-guidelines).
- **Icono de la app:** recurso incluido en `Caprichometro/Assets.xcassets`. Las fotos de las publicaciones pertenecen a sus usuarios.
- El repositorio no especifica una licencia propia para el código de la aplicación.
