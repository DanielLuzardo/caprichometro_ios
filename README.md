# 🟢 Caprichómetro para iOS

> Tus caprichos, tus dudas y tus planes en 5 minutos.

## ✨ Últimas funciones implementadas

- Borrado de la biografía dejando el campo vacío y pulsando Guardar; se persiste `bio: ""` y se actualiza el perfil tras confirmar la escritura.

- Cabecera de Inicio con foto de perfil real y título Caprichómetro centrado. Un contorno lima indica tu capricho más reciente aún abierto; al pulsar lo recupera y abre, y al terminar los cinco minutos desaparece. Sin capricho activo, el avatar abre tu perfil. La escucha se recupera al volver a la app.
- Invitaciones como Android: hoja nativa con username real y enlace HTTPS pulsable. Abre Amigos con el usuario buscado; el receptor envía la solicitud y la otra persona la acepta. El enlace es reutilizable y no crea amistades automáticamente.

- Creación con Chain of Responsibility y `Caprice.Builder`, siguiendo los patrones de Android. La pantalla y el guardado reutilizan las reglas de dominio: pregunta de seis caracteres, respuestas no vacías y diferentes. El Builder conserva foto, fecha original e ID devuelto por Firestore; 15 tests nuevos verifican estos recorridos.

- Carga optimizada como Android: consulta simple por `userId` y orden local, hasta cuatro consultas de caprichos concurrentes, caché de perfiles del feed durante 60 segundos y reutilización al volver a Inicio. El refresco manual vuelve a consultar y los cambios de cuenta/amigos invalidan el feed.

- Tests permanentes de votación dentro de `CaprichometroTests`: 18 de casos de uso/cálculo y 15 del ViewModel. Cubren los siete escenarios de Android y las regresiones de estados, escucha y veredictos cerrados de iOS; usan datos en memoria y un reloj fijo.

- Visor de fotos a pantalla completa desde el feed, votación y resultados: pellizco de 1× a 4,5×, arrastre, doble toque para ampliar a 2,5× o restablecer, botón de cierre y diseño oscuro como Android.

- Estados de votación con `PollState`, siguiendo Android: activa, votada, autor y cerrada. El ViewModel resuelve la fase desde sesión, voto, datos confirmados y fecha; las vistas la utilizan para opciones, porcentajes, cuenta atrás y resultados.

- Veredictos en Recuerdos propios y de amigos: reloj si siguen activos, círculo verde con check si gana la primera opción y rojo con cruz si gana la segunda. Empate o ausencia de votos no muestran marca de ganador. Reutilizan la lectura de Estadísticas, con carga y reintento.

- Pantalla «El veredicto», siguiendo Android: pregunta, foto opcional, ganador con trofeo, empate o ausencia de votos y desglose real. Se abre al terminar los cinco minutos y directamente al entrar en un capricho cerrado; permite volver y abrir el perfil del autor amigo.

- Votos y porcentajes en tiempo real en el detalle: tarjetas A/B con barras lima como Android, opción elegida y contador de amigos. Porcentajes visibles para autor, quienes ya votaron o al cerrar; ocultos antes de votar. Escucha cancelable, reintento y recuperación al volver del segundo plano.

- Voto real desde las dos opciones del capricho: un documento por UID, recuperación al reabrir, opción marcada, progreso y error/reintento. Valida autor, amistad, bloqueos y plazo; conserva un voto previo mediante transacción. Los resultados finales y los distintivos de veredicto en recuerdos ya están conectados.

## 📱 Estado actual de iOS

La aplicación iOS permite autenticarse, registrar perfiles con nombres de usuario, gestionar amistades, publicar caprichos y leer los de amigos en Inicio. Después del guardado abre la cuenta atrás y programa avisos locales de publicación y cierre.

El feed se consulta al cargar por primera vez, actualizar manualmente o cambiar los amigos/cuenta. Volver a Inicio reutiliza la última carga correcta, incluso si estaba vacía. Una escucha independiente detecta publicaciones nuevas de amigos para mostrar avisos mientras la app está abierta; no actualiza automáticamente el feed. Las opciones permiten guardar el voto y recuperar el propio al reabrir. El detalle escucha votos y muestra barras en tiempo real; al cerrar muestra el veredicto. Sigue pendiente recuperar automáticamente la pantalla activa al reiniciar sin pulsar un aviso. El perfil propio básico ya está disponible en su tercera pestaña. Los avisos abren el capricho concreto, directamente en resultados si ya ha cerrado.

## 🏗 Arquitectura y estructura del proyecto

La aplicación separa las reglas de negocio de SwiftUI y Firebase mediante tres capas:

- **Dominio (`Domain`):** modelos y contratos de repositorio. No depende de SwiftUI ni de Firebase.
- **Aplicación (`Application`):** casos de uso que coordinan las operaciones de dominio.
- **Infraestructura (`Infrastructure`):** vistas SwiftUI, ViewModels, adaptadores de Firebase, composición de dependencias e inicio de la aplicación.

```text
Caprichometro/
├── Domain/
│   ├── Authentication/
│   ├── Caprice/
│   ├── Friendship/
│   │   └── LoadIncomingFriendRequestsUseCase.swift
│   ├── Notification/
│   ├── UserProfile/
│   └── Validation/
├── Application/
│   ├── Authentication/
│   ├── Caprice/
│   ├── Friendship/
│   ├── Notification/
│   └── UserProfile/
└── Infrastructure/
    ├── App/
    │   ├── Bootstrap/
    │   └── Composition/
    ├── Authentication/
    ├── Caprice/
    ├── Notification/
    ├── Presentation/
    └── UserProfile/
```

### Dominio (`Domain`)

- `Caprice`, `UserProfile` y `Friendship` representan los datos del negocio.
- `AuthRepository`, `CapriceRepository`, `UserProfileRepository`, `FriendshipRepository`, `ImageStorageRepository` y `CapriceNotificationRepository` definen los puertos que necesita la aplicación.
- `CapriceFeedItem` une un capricho con el perfil de su autor. `Caprice` calcula `expirationTimestamp` a partir de su fecha de publicación.
- `UsernameRules` normaliza y valida los nombres de usuario.
- `Domain/Validation` contiene `Validator`, `BaseValidator`, `CapriceDraft`, los errores y la cadena de validadores de creación. `Caprice.Builder` utiliza esa misma cadena antes de entregar un modelo nuevo.

### Aplicación (`Application`)

- `AuthUseCases` coordina las operaciones de autenticación.
- `RegisterUserUseCase` valida el nombre de usuario, registra la cuenta y guarda su perfil.
- `SaveCapriceUseCase` prepara y persiste un capricho y devuelve el modelo completo con el ID de Firestore y su fecha original.
- `GetCapricesUseCase` consulta por propietario y `GetFriendsCapricesUseCase` reúne los caprichos recientes de amigos.
- `ScheduleCapriceNotificationsUseCase` pide autorización y coordina los avisos de publicación y cierre.
- `SearchUserByUsernameUseCase`, `SendFriendRequestUseCase`, `RespondToFriendRequestUseCase`, `RemoveFriendUseCase`, `BlockUserUseCase`, `GetBlockedUsersUseCase` y `UnblockUserUseCase` implementan los flujos de perfiles y amistades.
- `ObserveFriendshipsUseCase` expone las actualizaciones de relaciones mediante el protocolo de repositorio.
- `LoadIncomingFriendRequestsUseCase` carga solicitudes y amistades aceptadas, y también prepara esas listas con las relaciones recibidas de la escucha. Actualmente está ubicado en `Domain/Friendship`, aunque por responsabilidad corresponde a la capa `Application`.

### Infraestructura (`Infrastructure`)

- **Autenticación:** `FirebaseAuthRepository` adapta Firebase Authentication; `SocialSignIn` integra el acceso con Google.
- **Perfiles:** `FirestoreUserProfileRepository` guarda y busca perfiles e índices de nombres de usuario.
- **Amistades:** `FirestoreFriendshipRepository` guarda solicitudes, consulta relaciones y expone su observación con `AsyncThrowingStream` y `query.snapshots`.
- **Caprichos:** `FirestoreCapriceRepository` guarda caprichos y los consulta por propietario, ordenados por fecha y con un límite.
- **Imágenes:** `CapriceImageProcessor` reduce y comprime fuera del hilo principal. `Base64ImageStorageRepository` adapta el puerto de imágenes; `CapriceImageView` muestra datos Base64 o imágenes HTTPS y conserva la imagen cargada durante la cuenta atrás.
- **Notificaciones:** `UserNotificationsCapriceRepository` adapta el framework nativo `UserNotifications`.
- **Presentación:** las vistas SwiftUI muestran la interfaz y los ViewModels coordinan la interacción con los casos de uso.
- **Composición:** las clases de `Infrastructure/App/Composition` construyen las dependencias de cada flujo.
- **Inicio:** `AppDelegate` inicializa Firebase y registra el delegado que presenta las notificaciones con la app abierta.

## 🔄 Flujos implementados

### Registro e inicio de sesión

1. `AuthView` recoge los datos del usuario.
2. `AuthViewModel` valida los campos y coordina el envío.
3. `RegisterUserUseCase` normaliza y valida el nombre de usuario, comprueba su disponibilidad y registra la cuenta.
4. `FirebaseAuthRepository` se comunica con Firebase Authentication.
5. `FirestoreUserProfileRepository` guarda el perfil y reserva el nombre de usuario.

### Solicitudes y amigos

1. Al iniciar sesión, `ContentView` crea el ViewModel compartido e inicia una escucha de las relaciones del usuario.
2. Cada actualización prepara las solicitudes entrantes y los amigos aceptados, comprobando perfiles y bloqueos. El contador del icono refleja las solicitudes visibles.
3. `SearchUserView` busca un nombre de usuario y permite enviar una solicitud; el repositorio la guarda con estado `pending`.
4. Las solicitudes se pueden aceptar o rechazar. Rechazar guarda `declined` y permite reenviar después.
5. Eliminar un amigo borra la relación aceptada. Bloquear crea el bloqueo y elimina la relación en una misma transacción.
6. Las pantallas comparten la misma instancia del ViewModel. La actualización manual reinicia la escucha, y cerrar sesión la cancela y limpia las listas.

### Creación de caprichos

1. `CreateCapriceView` recoge el tipo, la pregunta y las dos opciones.
2. `CreateCapriceViewModel.canSave` consulta la cadena de dominio: pregunta no vacía, al menos seis caracteres, opciones no vacías y diferentes. La sesión y el progreso de foto/guardado siguen controlados en el ViewModel.
3. `SaveCapriceUseCase` reúne los campos mediante `Caprice.Builder`; `build()` normaliza, valida y construye el modelo con la fecha de publicación en milisegundos.
4. `FirestoreCapriceRepository` guarda el documento y devuelve su ID automático.
5. El caso de uso añade ese ID mediante el mismo Builder, conservando fecha y foto. El ViewModel asigna el modelo a `createdCaprice`, limpia el formulario y abre `ActivePollView`.
6. La pantalla recalcula cada segundo el tiempo hasta `timestamp + 300_000`; al vencer desactiva el voto, muestra el cierre unos 1,2 segundos y pasa al veredicto. No reinicia el plazo al volver a abrir.

### Chain of Responsibility y Builder

**La cadena** divide las validaciones en objetos pequeños enlazados: `NotBlankQuestionValidator` → `MinQuestionLengthValidator` → `NotBlankOptionsValidator` → `DifferentOptionsValidator`. Cada uno comprueba su regla y llama al siguiente solo si pasa. Un error detiene el recorrido y devuelve un `CapriceValidationError` concreto. `CapriceDraft` recorta espacios exteriores y centraliza la comparación de opciones sin distinguir mayúsculas; no se persiste.

**El Builder** reúne los datos con `setUserID`, `setType`, `setQuestion`, `setOptions`, `setImageURL` y `setTimestamp`/`setID` cuando correspondan. Cada setter devuelve el mismo Builder para encadenar llamadas. `build()` ejecuta la cadena y entrega un `Caprice` inmutable. Al añadir el ID del documento no cambia el plazo de cinco minutos ni modifica el valor previamente construido.

`CreateCapriceViewModel` usa la cadena para habilitar Guardar y conserva el aviso independiente de respuestas iguales. `SaveCapriceUseCase` usa el Builder, por lo que una llamada directa también rechaza una pregunta corta u opciones inválidas antes de escribir. Mantiene su firma pública. El inicializador de `Caprice` sigue disponible para lecturas y datos existentes; el ID previo al guardado sigue vacío y Firestore genera el definitivo. No se añaden reglas de negocio, campos ni cambios visuales.

Tests permanentes: `CapriceValidatorsTests` (8), `CapriceBuilderTests` (4) y tres nuevos en `SaveCapriceUseCaseTests` (ahora 4). Cubren orden y corte de la cadena, umbral de seis caracteres, normalización, errores, metadata, ID/fecha/foto y ausencia de escritura con entradas inválidas.

### Guardar un voto — primer paso de votación

1. `ActivePollView` conserva la pregunta, foto y cuenta atrás; sus dos opciones llaman a `ActivePollViewModel`. Antes de habilitarlas consulta el voto propio con `getUserVote`, usando el UID de sesión. Si ya existe, marca su opción y desactiva ambas. Los errores de lectura ofrecen reintento y no se interpretan como ausencia de voto.
2. `CastVoteUseCase` rechaza UID/ID vacíos, autor votando su capricho, opciones distintas de 1/2 y plazos vencidos. Utiliza `VoteRepository.castVote` y devuelve el voto confirmado por el repositorio.
3. `FirestoreVoteRepository` usa una transacción sobre `caprices/{capriceID}/votes/{UID}`. Lee el capricho actual, el voto previo, la amistad aceptada y ambos bloqueos antes de escribir. Comprueba de nuevo la sesión y la hora antes de la escritura. Un voto existente se devuelve sin cambiar su opción; el ID fijo por sí solo no garantiza esa conservación.
4. El documento conserva el formato Android: `option` entero 1/2, `voterId` y `timestamp` numérico en milisegundos. Las lecturas puntuales y Estadísticas siguen siendo compatibles. Android `057fad1` usa `set` en la misma ruta; el guardado iOS añade la transacción sin cambiar esos campos.
5. La vista muestra progreso y solo marca el voto al recibir confirmación. Desactiva duplicados y opciones al cerrar el plazo. Descarta respuestas canceladas o de otra cuenta; las previews existentes usan un repositorio ficticio y no inicializan Firebase. No se añaden dependencias ni cambios de reglas. Las comprobaciones de elegibilidad son del cliente; no se ha desplegado una política nueva de servidor.

El guardado anterior se amplía con la escucha y la pantalla de resultados descritas a continuación. Los resultados se aprovechan también en los distintivos de Recuerdos.

### Votos y porcentajes en tiempo real

1. `VoteRepository.observeVotes` expone un `AsyncThrowingStream<[Vote], Error>` y `ObserveVotesUseCase` comprueba el ID. El adaptador escucha `caprices/{capriceID}/votes` mediante `query.snapshots(includeMetadataChanges: true)`. Comparte el lector de datos con Estadísticas; no cambia campos ni escribe contadores en el capricho.
2. El adaptador espera snapshots confirmados por servidor y sin escrituras locales pendientes. Una caché vacía no se interpreta como cero votos: hasta la primera respuesta se muestra carga. Un snapshot confirmado vacío sí muestra cero. La cancelación del flujo cancela la tarea y retira el listener del SDK.
3. `ActivePollViewModel` mantiene el último recuento y `VoteSummary` calcula cantidades y porcentajes. Cada actualización reemplaza la lista completa. El autor ve los porcentajes; el amigo los ve tras votar o cuando cierra, como Android `057fad1`. El contador total se ve también antes de votar. Los enteros de las etiquetas se truncan como Android (por ejemplo, 66/33); las barras conservan la proporción decimal.
4. `PollOptionCard` reproduce las tarjetas Android: fondo `#1A1A1D`, lima `#D4FF00`, círculo A/B, check de selección, borde y barra animada de fondo. El contorno usa `strokeBorder` y las filas dejan 2 puntos laterales para que el `Form` no recorte sus bordes. Mantiene pregunta, foto, navegación al perfil y cuenta atrás. El reloj no consulta Firestore.
5. La tarea SwiftUI se identifica por sesión, acceso al autor, segundo plano y reintento. El ViewModel cancela y espera la observación anterior antes de iniciar otra; al salir/ir a segundo plano se cancela. Al volver retoma un solo listener. Al perder acceso o cambiar de cuenta limpia las cifras anteriores. Un error conserva el último recuento con reintento; no inventa ceros. Un voto confirmado por la escucha no se presenta como fallo porque llegue tarde un error de la petición de guardado.

Las previews usan flujos ficticios. No se cambian dependencias, reglas ni contratos persistidos. El ocultamiento de porcentajes antes de votar es presentación de cliente; no se añade una política de servidor. La pantalla final reutiliza ese mismo recuento mediante el flujo descrito a continuación.

### Resultados del capricho

1. `Domain/Voting/VerdictResult.swift` representa `.winner(option:)`, `.tie` o `.noVotes`, con el resumen numérico. `VerdictStrategy` permite sustituir el cálculo; `StandardVerdictStrategy` resuelve los tres casos, como la implementación real de Android `057fad1`. Los textos pertenecen a la vista.
2. `Application/Voting/CalculateVerdictUseCase` filtra los votos por el ID del capricho, crea `VoteSummary` y aplica la estrategia. No consulta ni escribe Firebase. La ausencia de votos se comprueba antes que el empate para no confundir 0/0 con 50/50.
3. `ActivePollViewModel.verdict` devuelve `nil` hasta la primera lista confirmada. `ResultView` recibe la misma instancia que el poll: reutiliza la observación existente, con una sola escucha activa como máximo. Un error conserva el último resultado conocido y ofrece reintento; un error inicial no se convierte en «Sin respuestas».
4. `ActivePollView` es la entrada común desde creación, feed, recuerdos y avisos. Si el plazo original ya venció, muestra resultados directamente. Si vence mientras se ve el poll, muestra el cierre unos 1,2 segundos y sustituye el contenido en la misma ruta. La tarea se cancela en segundo plano; al regresar comprueba la fecha real y muestra el resultado si ya cerró.
5. `ResultView` reproduce el fondo oscuro y lima de Android: cabecera «El veredicto», inicial del autor, etiqueta cerrada, pregunta/foto y opciones con barras, cantidades y porcentajes. Destaca al ganador con «🏆 GANADOR»; empate y cero votos tienen mensajes propios. Título/avatar abren el perfil del autor amigo conservando las comprobaciones de amistad.
6. La flecha y «Volver con mis amigos» cierran el detalle. Desde Crear limpian `createdCaprice` y seleccionan Inicio mediante el callback de `LoggedInView`; desde feed/recuerdos vuelven a la pantalla anterior y desde un aviso cierran su presentación. `ActivePollView` controla su barra de navegación para no duplicar la cabecera.

No se guardan resultados ni porcentajes nuevos en Firestore; la pantalla sigue recibiendo confirmaciones de la misma subcolección de votos después del cierre. Los distintivos de Recuerdos se calculan mediante el flujo de perfil descrito debajo. El visor de fotos está conectado en el feed, la votación y los resultados. `PollState` se describe en el apartado siguiente.

### Estados de votación (`PollState`)

`Domain/Voting/PollState.swift` define un enum de valor con cuatro casos, como Android: `active(remainingMillis:)`, `voted(selectedOption:remainingMillis:summary:)`, `author(remainingMillis:summary:)` y `expired(verdict:)`. Sus propiedades exponen tiempo, selección, resumen, veredicto y permisos de presentación; no importa Firebase ni SwiftUI.

`ActivePollViewModel.pollState(at:)` resuelve primero el vencimiento, después autor, voto propio y finalmente activa. Sin sesión devuelve `nil`; mientras falta comprobar el voto propio no asigna activa/votada. Un resumen o veredicto `nil` indica que aún no hay datos confirmados, para no inventar cero votos. El estado se deriva de los datos existentes y del reloj recibido; no se añade otro temporizador o listener.

`canVote` delega la fase en `allowsVoting` y mantiene el bloqueo durante carga/guardado. `ActivePollView` usa el estado para el mensaje, la selección, los porcentajes y la cuenta atrás; el contador total sigue disponible antes de votar, como Android. `ResultView` recibe el veredicto desde `expired`. Las cargas, errores, reintentos, controles de acceso y transición de 1,2 segundos se conservan por separado. No cambia el esquema de Firestore.

`loadedUserID` es observable porque `pollState(at:)` depende de él. Excluirlo con `@ObservationIgnored` impedía que `ResultView` se invalidara al recibir el primer snapshot de un capricho ya cerrado: el modelo calculaba el ganador pero la vista seguía cargando. Se reprodujo con `withObservationTracking` (0 invalidaciones antes, 1 después) y se añadió ese caso a la regresión.

### Foto opcional

1. El botón «Elegir foto» o «Cambiar foto» ofrece «Hacer foto» y «Elegir de la galería». `PhotosPicker` mantiene la selección desde la fototeca.
2. `CapriceCameraPicker` presenta la cámara nativa a pantalla completa, comprueba disponibilidad y solicita permiso con `AVCaptureDevice`. `NSCameraUsageDescription` explica el uso en el diálogo de iOS. Si el permiso está denegado ofrece abrir Ajustes; si se cancela la captura conserva la foto anterior.
3. La foto capturada se convierte a datos en segundo plano con `cameraImageData(from:)` y entra en el mismo `prepareImage` de la galería.
4. El ViewModel carga los datos, prepara una imagen de hasta 800 píxeles y la comprime a WebP al 75 % mediante `SDWebImageWebPCoder`. Mientras se prepara, el guardado está desactivado.
5. `UploadCapriceImageUseCase` llama a `ImageStorageRepository`; el adaptador Base64 devuelve `data:image/webp;base64,...`.
6. El guardado añade ese valor al campo opcional `imageUrl`. Sin foto se conservan los seis campos anteriores.
7. El poll muestra la foto junto a la pregunta y la cuenta atrás. Quitarla o terminar de publicar limpia la selección. La carga cancelada no vuelve a colocar una foto eliminada.
8. Las tarjetas del feed muestran la foto opcional bajo la pregunta mediante `CapriceImageView`. Los caprichos sin foto mantienen su tarjeta de texto.

### Ampliar fotos en feed, votación y resultados

1. `ActivePollView` convierte la foto en un botón y mantiene `showsPhoto`. Un único `.fullScreenCover` abre `FullScreenImageViewer`; `ResultView` solicita la misma apertura mediante `onOpenPhoto`. El contenedor del capricho es un `ZStack` estable, compartido por poll/resultados y la presentación de la foto.
2. `FullScreenImageViewer` reproduce el fondo negro al 94 %, foto ajustada completa, cierre circular y ayuda inferior de Android. Se cierra con el botón, el gesto de escape accesible o un toque simple cuando está sin ampliar.
3. `CapriceImageView` conserva su lector de Base64/HTTPS, errores, `loadedSource` y tarea por fuente. Sus nuevos parámetros opcionales activan `ZoomableImageView` cuando hay escala enlazada; sin ellos conserva la presentación anterior de miniaturas/feed.
4. `ZoomableImageView` adapta un `UIScrollView` con `UIImageView`. UIKit maneja pellizco/paneo de 1× a 4,5×; un doble toque amplía a 2,5× sobre el punto pulsado o restaura. Ajusta y centra la imagen al cambiar el tamaño disponible. Una actualización de SwiftUI con la misma imagen no reinicia el zoom.
5. El coordinador comunica la escala a SwiftUI para mostrar la ayuda; difiere esa actualización fuera del layout y deja de publicar al cerrar. La foto conserva su lector cancelable y no consulta Firestore. El temporizador mantiene la fecha original de cierre.

`CapriceFeedView` conserva una `PhotoRoute` con el ID y la imagen de la publicación pulsada. La foto tiene un botón independiente y abre el mismo visor mediante una sola `.fullScreenCover(item:)` fuera de las filas. El nickname abre el perfil; tipo, pregunta, opciones y tiempo abren el capricho. Los botones son hermanos con estilo plano, sin acciones anidadas. Creación y recuerdos mantienen su presentación actual. No se añaden paquetes, permisos, campos ni reglas.

### Perfil propio

La presentación sigue el perfil Android: fondo `#0D0D0D`, acento `#B8E636`, márgenes de 18 puntos, avatar de 104 puntos, nombre centrado, selector de recuerdos con indicador lima y tarjetas de tres columnas con los mismos degradados. Los colores del avatar y las tarjetas usan el hash UTF-16 estable de Android. El `@username` ocupa la línea secundaria; debajo se muestra la biografía de Firestore si existe, tanto en el perfil propio como en el de amigos. No se añade texto de demostración a perfiles sin bio.

1. `LoggedInView` mantiene un `ProfileViewModel` en `@State` y presenta `ProfileView` en la tercera pestaña.
2. `UserProfileComposition.makeProfileViewModel()` inyecta el caso `GetUserProfileUseCase`, el repositorio existente y una función para consultar el UID actual de Firebase Auth.
3. El caso de uso lee `users/{uid}` mediante `UserProfileRepository.findByID`. Distingue un perfil ausente de un error de consulta; no crea perfiles ni cambia el esquema.
4. `ProfileViewModel` mantiene perfil y recuerdos con estados de carga y error independientes. Solicita el usuario y sus últimos 50 caprichos en paralelo mediante los casos de uso existentes. Comprueba cancelación, versión y UID antes de publicar resultados; un refresco fallido conserva los recuerdos visibles.
5. `ProfileView` muestra avatar de inicial, nombre derivado del username y `@username`, con reintento y pull-to-refresh. El engranaje abre `ProfileSettingsView`, con Editar perfil, Amigos, Notificaciones, Privacidad y Cerrar sesión. El `+` abre directamente el editor de biografía. La fila de resumen cuenta los caprichos cargados y cerrados (hasta 50); «hice caso» se calcula automáticamente tras cargar el perfil y sus recuerdos, sin abrir Estadísticas. Los dos iconos permiten alternar Recuerdos y Estadísticas. La preview usa repositorios ficticios sin Firebase.

6. La sección Recuerdos usa `LazyVGrid` de tres columnas y `ProfileMemoryCard`. Las fotos se recortan dentro de la tarjeta; sin foto muestra un fondo e icono por tipo, pregunta y opciones. El reloj común del perfil comprueba el cierre cada minuto; solo si cambian los ID cerrados solicita resultados, sin repetir consultas por cada tick.
7. `NavigationLink(value:)` y `navigationDestination(for:)` abren `ActivePollView` con el capricho seleccionado, incluidas sus fotos y su fecha original. Los cerrados muestran directamente `ResultView`.

8. `ProfileDecisionStatistics.verdicts` conserva un `VerdictResult` por ID de capricho. `GetProfileStatisticsUseCase` reutiliza las lecturas existentes de votos cerrados y llama a `CalculateVerdictUseCase`; el mismo resultado alimenta «Hice caso» y las tarjetas. No se duplica la consulta al alternar Recuerdos/Estadísticas.
9. `ProfileMemoryCard` muestra el círculo de 26 puntos de Android: reloj activo, check verde `#9EE03A` para primera opción o cruz roja `#E5484D` para segunda. No pone marca para empate, cero votos o un resultado aún no disponible. VoiceOver distingue esos estados. Si falla la carga se ofrece reintento en Recuerdos y se conservan resultados anteriores para el mismo conjunto.

No se añade otra escucha, un campo de recuerdo ni una colección nueva; los recuerdos son los caprichos existentes. Son lecturas puntuales: un voto confirmado más tarde se recoge al refrescar el perfil o reintentar, sin listener por tarjeta.

### Estadísticas del perfil

1. `ProfileView` alterna Recuerdos y Estadísticas con `@State`, indicador lima y cabecera como Android. En el perfil propio, la flecha de estadísticas vuelve a Recuerdos y el menú abre ajustes; en un perfil de amigo vuelve a la pantalla anterior.
2. `ProfileCategoryStatistics` clasifica por `Caprice.type`, sin distinguir mayúsculas: Compras, Planes, Ropa y Otros. Cada capricho se cuenta una vez. Las cifras usan la misma lista de hasta 50 caprichos del perfil, sin nuevas consultas para las categorías.
3. `GetProfileStatisticsUseCase` selecciona las dudas cuyo plazo de cinco minutos ha terminado y consulta sus votos concurrentemente por `VoteRepository.getVotes`. `FirestoreVoteRepository` hace lecturas puntuales de servidor de `caprices/{capriceID}/votes`; admite el mismo formato Android, omite opciones que no sean 1/2 y propaga errores reales.
4. La métrica titulada «Hice caso» reproduce el cálculo Android: **dudas cerradas donde gana answer1 / total de dudas cerradas**, con porcentaje entero. Empates y dudas sin votos permanecen en el denominador, sin sumar victorias. No registra si el usuario hizo la compra o siguió una decisión. La tarjeta explica el significado y el texto X de Y usa esas mismas cantidades. Sin dudas cerradas muestra `—`.
5. Tras cargar el perfil y sus recuerdos, `ProfileViewModel.load()` consulta automáticamente los votos de las dudas cerradas para completar «Hice caso» en la cabecera. Funciona en perfiles propios y de amigos. Abrir Estadísticas reutiliza el resultado o la consulta que ya esté en marcha para esos ID; refrescar el perfil o pulsar Reintentar permite volver a consultarlo. El reloj común de `ProfileView` solo inicia otra carga cuando cambia el conjunto de dudas cerradas, tanto en Recuerdos como en Estadísticas; el cambio de pestaña no cancela esa tarea. El reintento explícito tiene su propia tarea para no forzar nuevas lecturas en actualizaciones posteriores del reloj.

Con dudas cerradas sin votos, el porcentaje es `0 %`; sin dudas cerradas, la cabecera conserva `—`. Los votos existentes en Firebase, incluidos los creados desde Android, pueden dar un porcentaje distinto de cero antes de emitir votos desde este dispositivo. Un fallo de lectura se muestra como error y no se convierte en cero.
6. Las cargas tienen progreso/error/reintento, control de versión, UID de sesión, propietario visitado y cancelación al salir. Si falla un refresco se conserva el resultado anterior, con su mensaje de error; un fallo inicial no se representa como 0 %. «Ver todas» sigue siendo texto visual, como Android.

Estadísticas solo lee votos existentes, emitidos desde Android o iOS. Su flujo no añade escrituras ni listeners. La emisión puntual desde `ActivePollView` se describe en el apartado de votación; el detalle escucha votos en tiempo real y su pantalla de resultados reutiliza ese flujo.

### Biografía en Firestore

1. `UserProfile.bio` es un `String` con valor inicial vacío. Los lectores por UID y username usan `bio` si es una cadena; si falta o tiene otro tipo, usan `""` sin invalidar el perfil antiguo. Los perfiles con bio la muestran al abrir o refrescar, propios y de amigos.
2. `ProfileBiographyEditor` conserva el diseño y el borrador separado. Cancelar descarta cambios; Guardar espera el resultado asíncrono, muestra progreso y mantiene el texto si falla. Dejar el campo vacío y pulsar Guardar borra la biografía mediante el mismo flujo; Cancelar sigue descartando cambios.
3. `ProfileViewModel.saveBiography` obtiene el UID de sesión, permite editar solo el perfil propio y llama a `UpdateUserBiographyUseCase`. El caso de uso valida el UID y admite también una cadena vacía; delega en el puerto `UserProfileRepository.updateBiography`.
4. `FirestoreUserProfileRepository` comprueba el UID y llama a `updateData(["bio": biography])` sobre `users/{uid}`. No cambia username, fecha de alta ni reservas, y no recrea un perfil eliminado. El modelo visible se actualiza después de confirmarse la operación.
5. Se ignoran respuestas canceladas o de otra cuenta y lecturas antiguas que pudieran sobrescribir una bio recién guardada. La edición mantiene progreso/error separados de las cargas de perfil y recuerdos.

El campo es opcional; no hay migración de usuarios ni escrituras de texto de ejemplo. La lectura es puntual al abrir/actualizar, sin escucha nueva de perfiles. Android ya persiste el mismo campo y también permite vaciarlo. Android recorta espacios exteriores; iOS conserva el texto introducido. El esquema y la compatibilidad están en `architecture/firebase-data-contract.md` del repo docs.

### Ajustes y desbloqueo

1. `UserProfileComposition.makeProfileSettingsViewModel()` inyecta `GetBlockedUsersUseCase`, `UnblockUserUseCase` y el proveedor del UID de sesión.
2. Amigos cierra la hoja y abre `SearchUserView`, reutilizando el estado compartido; Notificaciones abre los ajustes nativos de la app. Cerrar sesión utiliza el flujo de `ContentView`, con su alerta y reinicio de la escucha si falla.
3. Privacidad consulta `userBlocks/{uid}/blockedUsers`, resuelve los perfiles mediante `UserProfileRepository` y los ordena por username. Omite perfiles ausentes o mal formados; los errores reales permiten reintentar y cargar no elimina documentos.
4. Desbloquear elimina únicamente `userBlocks/{UID de sesión}/blockedUsers/{UID elegido}`. La fila se conserva mientras se confirma la operación y si falla; tras el éxito limpia también el estado de bloqueo del resultado de búsqueda. No modifica la amistad ni el bloqueo inverso.
5. El ViewModel descarta resultados antiguos, cancelados o de otra cuenta. Cerrar la hoja cancela sus tareas y limpia los bloqueados visibles. No se añaden campos de Firebase ni escuchas de amistades.

### Eliminar cuenta

1. El botón rojo de Privacidad muestra una confirmación que enumera lo que se borra. Las cuentas con contraseña la confirman en un `SecureField`; las de Google reutilizan el selector existente. La contraseña solo permanece temporalmente en el formulario y la operación.
2. `DeleteAccountUseCase` comprueba el UID de sesión y llama a `reauthenticateForAccountDeletion` antes de borrar datos. Si falla la identidad o se cancela Google, no comienza la limpieza.
3. `deleteCaprices(for:)` consulta todos los caprichos cuyo `userId` coincide con el UID, sin el límite de 50 de los recuerdos. Consulta páginas de hasta 450 caprichos y limpia primero sus subcolecciones `votes` en lotes repetidos de hasta 450. Conserva cada padre mientras limpia sus votos para poder reintentarlo si falla, y después elimina ese capricho individualmente, sin agrupar padres con fotos Base64 grandes en un mismo lote. Después, `deleteBlocks(for:)` limpia los bloqueos salientes `userBlocks/{uid}/blockedUsers`, y `deleteFriendships(for:)` las relaciones cuyo `memberIDs` contiene el UID, también en lotes de 450. `deleteProfile(for:)` busca las reservas por su `uid` y borra las que aún pertenecen a ese usuario y `users/{uid}` en una transacción. Cada error detiene el flujo antes de eliminar Auth.
4. Solo tras la limpieza se llama a `AuthRepository.deleteAccount(userID:)`. El adaptador usa `User.delete()` y limpia la sesión de Google. La observación de Auth ya existente devuelve la app al acceso y detiene las escuchas de la sesión.
5. Durante el borrado se desactivan las acciones y el cierre por deslizamiento de la hoja. Los fallos distinguen autenticación, limpieza incompleta y cuenta de Auth todavía activa. La operación se puede reintentar aunque el perfil ya no exista; el engranaje sigue accesible en ese caso.

El alcance incluye **caprichos propios, todos los votos de esos caprichos, bloqueos creados por la cuenta, amistades, perfil, reservas del username y cuenta de Auth**, como Android `851d2dc`. No elimina votos propios en caprichos ajenos ni bloqueos creados por otras cuentas. Firestore no elimina subcolecciones al borrar un documento; por eso los votos se limpian explícitamente antes del capricho. Firestore y Auth no comparten una transacción; un fallo de red tras limpiar datos puede dejar el borrado incompleto y se informa expresamente, sin presentarlo como éxito. No hay cambios en campos, reglas, dependencias ni funciones desplegadas.

### Perfiles de amigos

1. `SearchUserView` y `CapriceFeedView` guardan el UID seleccionado en `selectedFriendID`. Se puede pulsar el nombre/avatar de la lista de amigos, elegir «Ver perfil» en su menú o tocar el `@nickname` del feed o del detalle del capricho. Eliminar y bloquear mantienen su comportamiento.
2. La ruta abre `FriendProfileView`, que crea su propio `ProfileViewModel` mediante `UserProfileComposition.makeProfileViewModel(targetUserID:)`. No reemplaza el ViewModel de la pestaña Perfil.
3. El ViewModel distingue el UID de la sesión del UID visitado. Los casos de uso existentes leen `users/{amigoUID}` y sus últimos 50 caprichos; las respuestas se comprueban contra la sesión que inició la carga.
4. `ProfileView` reutiliza el diseño Android y distingue el modo propio mediante `isOwnProfile`. El visitante muestra flecha de vuelta y `@username` superior, sin engranaje, `+` ni hoja de cuenta. Los caprichos abren `ActivePollView` con el autor, evitando el título «Tu capricho».
5. `ActivePollView` abre el perfil usando `caprice.userID` al tocar el `@username` del autor. El botón solo está activo si aparece en la lista compartida de amigos. `ContentView` entrega esa misma instancia a la hoja de notificaciones para que también funcione desde un aviso; volver conserva el capricho y su cierre originales.
6. `FriendProfileView` utiliza la lista compartida de amigos aceptados/no bloqueados para decidir si está disponible. Si el UID deja de aparecer, se retira la ruta y se cancela la carga. No se abre otra escucha de amistades. Es un control de navegación del cliente; no modifica las reglas de Firestore.

### Opciones desde el perfil de un amigo

`ProfileView` muestra los tres puntos en modo visitante y delega en `FriendProfileView`. `FriendProfileOptionsView` presenta una hoja oscura con el `@username`, las dos acciones, márgenes de 24 puntos y esquinas de 28, siguiendo Android `057fad1`. Primero se cierra la hoja y después aparece la confirmación, para no presentar dos diálogos simultáneos.

La tarea de la vista reutiliza `FriendRequestsViewModel.removeFriend` o `blockUser`; no crea otro ViewModel de amistades ni otra escucha. Mientras espera, muestra progreso y desactiva acciones. Solo vuelve atrás al confirmar el éxito; un error mantiene el perfil y permite volver a intentarlo desde el menú. Las respuestas canceladas o de otra sesión no modifican la lista ni publican errores. Desde el buscador, los callbacks limpian el estado de solicitud tras eliminar o marcan el resultado como bloqueado. No cambian el contrato de Firebase, las reglas ni las acciones de dominio existentes.

### Feed de amigos

1. El caso de uso obtiene amigos aceptados y no bloqueados mediante el cargador existente.
2. Consulta hasta 20 caprichos por amigo, ordenados por `timestamp` descendente, combina las listas y conserva los 20 más recientes en total.
3. Inicio muestra el autor, tipo, pregunta, opciones y antigüedad de publicación. Ofrece carga, lista vacía, error con reintento y actualización manual. Cada tarjeta muestra los minutos restantes o cuánto hace que cerró la votación.
4. Pulsar el `@nickname` abre `FriendProfileView` con el UID del autor. Tipo, pregunta, opciones y tiempo abren el capricho mediante una ruta que conserva el modelo y el nombre del autor, aunque se refresque el feed. La foto abre el visor de zoom mediante otra ruta que conserva su ID e imagen. Los botones de perfil, foto y contenido son hermanos con estilo plano. El detalle conserva pregunta, opciones, foto y fecha de cierre originales.
5. Las consultas son puntuales. La antigüedad se recalcula cada 60 segundos como «Ahora», minutos, horas o días; no vuelve a consultar Firestore.

Las tarjetas reutilizan `CapriceImageView` para mostrar fotos Base64 o HTTPS debajo de la pregunta y antes de las opciones. La imagen tiene su propio botón para abrir el visor con zoom; pregunta y opciones conservan la apertura del poll. Se utiliza `imageURL` de los caprichos ya consultados; no se añade una consulta a Firestore por foto. Un error de imagen se muestra dentro de su tarjeta.

### Optimización de las lecturas de caprichos

`FirestoreCapriceRepository.getCaprices` consulta solo `userId`, decodifica los resultados, ordena por `timestamp` descendente y después aplica el límite. Como Android `develop` `2b5dc13`, esa lectura puntual no necesita el índice compuesto de usuario/fecha. Devuelve los más recientes para feed, Recuerdos y recuperación del último aviso; las escuchas de avisos mantienen su consulta anterior.

**Coste del enfoque:** se leen todos los documentos del propietario antes de recortar a 20, 50 o 1. No reduce las lecturas de esa consulta; con historiales grandes habrá que valorar una consulta indexada/paginada. No se ha medido una mejora de tiempo contra Firebase real.

`GetFriendsCapricesUseCase` combina las consultas con `withThrowingTaskGroup`, hasta cuatro en vuelo. Al terminar una inicia la siguiente; después ordena todos los resultados y conserva los 20 más recientes. Las cancelaciones se propagan y los errores continúan mostrándose, sin convertir un fallo de permisos/red en un feed vacío. Los modelos inmutables `Caprice`, `UserProfile` y `CapriceFeedItem` son `Sendable`.

`CachedUserProfileRepository` envuelve el repositorio Firestore solo en la composición del feed: guarda perfiles por UID en memoria durante 60 segundos y descarta la caché al cambiar de cuenta. No guarda perfiles ausentes ni fallos. Las escrituras delegadas actualizan o invalidan la entrada; una respuesta antigua no rellena la caché después de una invalidación. Las comprobaciones de amistad/bloqueo siguen consultando su repositorio.

`CapriceFeedViewModel.loadIfNeeded` conserva la última carga correcta por cuenta y lista de amigos; `load` fuerza un refresco. La tarea de `CapriceFeedView` depende de esas identidades. Un cambio de amistades elimina las tarjetas anteriores antes de consultar; una carga fallida/cancelada puede reintentarse. No se cambia el diseño de la pantalla ni se añade una escucha de caprichos al feed. La recuperación de avisos ya consultaba amigos concurrentemente y se conserva.

Se añaden 19 tests permanentes: `GetFriendsCapricesUseCaseTests` (5), `CapriceFeedViewModelTests` (7) y `CachedUserProfileRepositoryTests` (7), con dobles en `CapriceLoadingTestDoubles.swift`.

### Notificaciones locales

1. Tras guardar, el ViewModel llama a `ScheduleCapriceNotificationsUseCase` con el capricho completo.
2. Se solicita permiso para avisos y sonido. Si se deniega, el capricho sigue guardado correctamente.
3. Se registra primero el aviso para la fecha de cierre y después el de publicación, si todavía queda tiempo. Registrar el aviso de cierre no espera cinco minutos.
4. `AppDelegate` permite banner, centro de notificaciones y sonido con la app abierta. Una solicitud ya programada queda a cargo de iOS en segundo plano o con la app cerrada.
5. Los fallos de avisos se registran con `[CapriceNotifications]` y no convierten la publicación en un error. La preview de creación utiliza repositorios ficticios de caprichos y notificaciones.

### Avisos de caprichos de amigos con la app abierta

1. `LoggedInView` reutiliza los amigos aceptados y no bloqueados de la instancia compartida de `FriendRequestsViewModel`; no abre otra escucha de amistades.
2. Al entrar, `FriendCapriceNotificationsViewModel` consulta en el servidor el capricho más reciente de cada amigo mediante `GetCapricesUseCase` con `limit: 1`. Si no se había notificado, muestra solo ese; no descarga ni notifica todas las publicaciones pendientes. Sin historial previo, avisa una vez por el último de cada amigo.
3. `UserDefaultsCapriceNotificationHistoryRepository` conserva en el teléfono el ID y la fecha del último aviso aceptado por iOS para cada pareja cuenta/amigo. Sobrevive al cierre de la app, separa las cuentas y evita repetir ese capricho o avisar por otros anteriores. No significa que el usuario haya leído el aviso. Un permiso denegado o un fallo de entrega no se marca como notificado.
4. La recuperación permite avisar del último capricho aunque ya haya cerrado. El banner muestra el `@username`, la pregunta y la hora límite o la fecha/hora de cierre, sin un contador que se actualice dentro del aviso.
5. Mientras la app está abierta, `ObserveFriendCapricesUseCase` escucha nuevas publicaciones posteriores al inicio de cada escucha. El adaptador usa `userId` y `timestamp` descendente. Se prepara antes de consultar el último para cubrir publicaciones que lleguen durante esa consulta; el historial evita duplicarlas. Los avisos en directo siguen comprobando el plazo antes y después del permiso.
6. Las tareas están ligadas a `.task(id:)` y se cancelan en segundo plano o al salir de la sesión. Un error al recuperar el último capricho o en la escucha de un amigo no detiene las demás escuchas; aparece un mensaje con reintento.
7. No hay Cloud Messaging, tokens de dispositivo, colección nueva ni envío desde un servidor. Cada iPhone consulta los documentos compartidos y genera sus avisos locales al estar abierto o volver a entrar. Android puede publicar con el formato actual; su recepción de avisos necesita su propia implementación.

Con el permiso denegado no aparecen banners. El feed sigue teniendo actualización manual. Los avisos del autor ya programados conservan su funcionamiento.

### Abrir un capricho desde una notificación

1. `AppDelegate` recoge la pulsación normal del aviso, obtiene `capriceID` y lo guarda en `CapriceNotificationRouter`. Descartar un aviso no abre nada. El router se comparte con SwiftUI desde el arranque, de modo que conserva la petición hasta que la sesión y su interfaz estén preparadas.
2. `ContentView` presenta `NotificationCapriceView`, con carga, error, reintento y botón para cerrar y volver a la pantalla anterior. La carga se cancela al cerrar o cambiar de aviso.
3. `GetNotificationCapriceUseCase` solicita el documento exacto mediante `CapriceDetailsRepository`; el adaptador Firestore lo lee del servidor por su ID. No depende de que esté entre los 20 caprichos del feed ni de que siga abierto.
4. Si es propio, abre `ActivePollView` como «Tu capricho». Si es de otra persona, resuelve al autor entre los amigos aceptados y no bloqueados y muestra su `@username`. Mantiene la foto, las opciones y la fecha original de cierre.
5. Los avisos nuevos incluyen también `recipientUserID` para detectar una pulsación desde otra cuenta. Los avisos antiguos que solo contienen `capriceID` siguen pasando la comprobación de acceso propia/de amigos. Los documentos borrados, mal formados, sin acceso o con errores reales de consulta tienen un mensaje de error; no se inventa un capricho de reemplazo.

Este flujo no cambia las reglas de Firestore ni sustituye su protección: la comprobación de amistad y bloqueo sigue siendo una comprobación del cliente.

## ☁️ Datos guardados en Firestore

- `users/{uid}`: nombre de usuario y fecha de creación del perfil.
- `usernames/{username}`: UID asociado al nombre de usuario, para comprobar su disponibilidad y buscar perfiles.
- `friendships/{uid1_uid2}`: dos UID ordenados, `requestedBy`, estado y marcas de tiempo.
- `userBlocks/{blockerID}/blockedUsers/{blockedUserID}`: bloqueo direccional con `createdAt`. Se guarda separado de la amistad.
- `caprices/{documentId}`: tipo, pregunta, dos opciones, fecha en milisegundos, UID del propietario y `imageUrl` opcional.

El ID del capricho se obtiene del documento. `expirationTimestamp` se calcula a partir de `timestamp`; no se añaden campos de ID, cierre o votos. El campo opcional `imageUrl` comparte el formato Android: URL HTTPS o WebP en Base64. iOS publica Base64, lee el campo si existe y muestra la foto en el feed y el poll; los documentos antiguos sin foto siguen siendo válidos.

Los estados actuales son `pending`, `accepted` y `declined`. Una solicitud rechazada puede reenviarse: se reutiliza el documento y vuelve a `pending` con nuevas fechas. Si se guardó algún rechazo con el valor provisional `rejected`, también permite reenviar.

Android e iOS ya comprueban los bloqueos en sus clientes. Ambos permiten listar los perfiles bloqueados y desbloquear desde Perfil > Ajustes > Privacidad, eliminando solo el bloqueo propio y sin restablecer la amistad. Las reglas específicas de protección de bloqueos siguen pendientes. El formato y las diferencias de lectura están en el [contrato compartido de Firebase](shared-docs/architecture/firebase-data-contract.md).

## 🧰 Requisitos para abrir el proyecto

- Xcode y el proyecto `Caprichometro.xcodeproj`.
- Un proyecto Firebase configurado para la aplicación iOS.
- `GoogleService-Info.plist` añadido al target de la aplicación.
- Firebase Authentication con correo y contraseña activado. Para Google Sign-In, también se necesita habilitar Google y configurar su esquema URL.
- Cloud Firestore habilitado y reglas que permitan las operaciones requeridas por usuarios autenticados.

## 🧪 Tests de votación

Los tests son programas pequeños que ejecutan una situación conocida y comprueban el resultado esperado. Por ejemplo: el autor intenta votar y recibe `ownCaprice`; dos opciones con un voto cada una producen un empate. No requieren crear usuarios ni votos reales en Firebase.

- `CaprichometroTests/VotingUseCasesTests.swift`: 18 tests sobre guardado válido, autor, sesión, opciones, plazo exacto de cinco minutos, errores, snapshots, mayorías, porcentajes, empate y ausencia de votos.
- `CaprichometroTests/ActivePollViewModelTests.swift`: 15 tests sobre carga/restauración, cuatro estados de `PollState`, visibilidad de porcentajes, reintento, doble pulsación, actualizaciones, cancelación, cambio de cuenta y la regresión que dejaba cargando veredictos antiguos.
- `CaprichometroTests/VotingTestDoubles.swift`: repositorio y sesión ficticios, votos de ejemplo y hora fija. Sustituyen las dependencias externas mediante los protocolos del dominio; no prueban el SDK ni los permisos reales de Firestore.

Los tres archivos pertenecen a `CaprichometroTests` por la carpeta sincronizada del proyecto; no añaden dependencias ni cambian el target de la app. Para ejecutarlos en Xcode, abre `Caprichometro.xcodeproj`, selecciona el esquema `Caprichometro` y un destino de pruebas, y pulsa **Product > Test (`⌘U`)**. En el navegador de tests (`⌘6`) puedes ejecutar una suite o un caso por separado.

## Verificación de los últimos cambios

- El 8 de noviembre de 2026 compiló el borrado de biografía en `develop` con SDK 27.2 para iOS Simulator arm64, sin simulador/Canvas. Pasaron 30 comprobaciones de biografía con repositorios ficticios, adaptando las existentes para permitir vacío y comprobar el perfil tras borrar y reabrir. Incluyen metadatos, fallos/reintento, permisos de edición, cancelación y sesión. No se ejecutaron suites XCTest ni se escribió en Firebase real. Pendiente comprobar Guardar vacío/Cancelar y la reapertura en iPhone.

- El 10 de noviembre de 2026 se incorporaron Chain of Responsibility y Builder, sobre `8cade8b`, contrastados con Android `develop` `2b5dc13`. El esquema `Caprichometro` y el target real de tests compilan con `build-for-testing`, SDK 27.2, arm64 y destino genérico iOS Simulator, sin firma ni arranque de simulador/Canvas. Los mismos fuentes puros y tests ejecutados en un runner SwiftPM temporal macOS superan **84 XCTest, 0 fallos** (15 nuevos y 69 anteriores), más el ejemplo inicial de Swift Testing. La integración del formulario se compiló y revisó; no se ejecutó la interfaz ni se accedió a Firebase real.

- El 10 de noviembre de 2026 compiló la optimización con `build-for-testing`, esquema `Caprichometro`, SDK 27.2, arm64 y destino genérico iOS Simulator, sin firma ni arranque de simulador/Canvas. Los mismos fuentes de producción/test se ejecutaron en un runner SwiftPM temporal para macOS: **69 XCTest superados, 0 fallos** (19 nuevos y 50 anteriores), más el ejemplo inicial de Swift Testing. Las pruebas verifican concurrencia máxima, orden/límite global, cancelación, errores, caché, cambios de sesión/amigos y refresco. La consulta real del SDK se revisó en código; no se accedió a Firebase ni se midió latencia real.

- El 10 de noviembre de 2026 se añadieron 33 tests permanentes de votación. `build-for-testing` del esquema `Caprichometro` compiló el target real `CaprichometroTests` para iOS Simulator arm64, SDK 27.2. Un runner temporal SwiftPM en macOS ejecutó sin modificar los mismos archivos de tests y el código puro de dominio/aplicación más los ViewModels: **50 XCTest superados, 0 fallos** (33 nuevos y 17 existentes). El ejemplo inicial de Swift Testing también pasó. No se arrancó simulador/Canvas ni se accedió a Firebase. El runner queda fuera del repo; los tests sí se versionan dentro del proyecto.

- El 10 de noviembre de 2026 compiló el acceso al visor desde el feed con SDK 27.2 para iOS Simulator arm64. Se revisaron las tres rutas independientes (perfil, foto y capricho), los botones hermanos y el presentador único fuera de las filas. Se reutiliza el visor existente y no cambian consultas, campos o dependencias. No se abrió simulador/Canvas ni se ejecutaron interacciones, suites XCTest o Firebase real.

- El 9 de noviembre de 2026 compiló el visor de fotos para iOS Simulator arm64 con SDK 27.2, sin abrir simulador/Canvas. Se revisaron los dos accesos, la presentación única, los límites de escala, la conservación de la misma imagen durante actualizaciones y la cancelación de callbacks al desmontar. No se ejecutaron gestos en dispositivo, suites XCTest ni operaciones en Firebase; esta revisión no se presenta como una prueba de interacción.

- El 9 de noviembre de 2026 compiló `PollState` para iOS Simulator arm64 con SDK 27.2, sin abrir simulador/Canvas. Pasaron 76 comprobaciones temporales con flujos ficticios: las 46 de votos/veredicto existentes y 30 de estados/observación, fecha exacta de cierre, selección, carga sin cifras ficticias, sesión, errores y ausencia de listeners adicionales. No se ejecutaron suites XCTest ni se accedió a Firebase real; las suites permanentes se incorporan el 10 de noviembre de 2026, como se describe arriba.

- El 8 de noviembre de 2026 compilaron los veredictos de Recuerdos con SDK 27.2 para iOS Simulator arm64, sin simulador/Canvas. Un ejecutable temporal superó 69 comprobaciones de recuerdos/Estadísticas con repositorios ficticios: las 42 anteriores más 27 sobre resultados por ID, mayorías, empate, cero votos, perfil visitante, carga compartida, errores/reintento, cierre, límite 50, cancelación y respuestas antiguas. No se ejecutaron suites XCTest ni se accedió a Firebase real. Pendiente revisar en iPhone los círculos sobre tarjetas con/sin foto, la transición tras cierre, el cambio de pestaña y la apertura de resultados.

- El 8 de noviembre de 2026 compiló la pantalla de resultados para iOS Simulator arm64 con SDK 27.2, sin firma ni arranque de simulador/Canvas. Superó 17 comprobaciones temporales del cálculo (mayorías, empate, cero votos, porcentajes, opciones inválidas, votos de otro capricho y estrategia sustituible) y 46 de integración con flujos ficticios, incluidas las 39 de escucha anteriores más cálculo tras snapshots, ausencia de resultado antes de cargar, errores y pérdida de acceso. No se ejecutaron suites XCTest ni se accedió a Firebase real. Pendiente probar en iPhone la transición al cerrar, apertura directa, foto, autor y regreso desde Crear/feed/recuerdos/avisos.

- El 8 de noviembre de 2026 compiló la escucha de votos con SDK 27.2 para iOS Simulator arm64, sin abrir simulador ni Canvas. Un ejecutable temporal superó 39 comprobaciones con flujos y repositorios ficticios: porcentajes, visibilidad por rol/voto/cierre, snapshots sucesivos, voto desde otro dispositivo, errores/reintento, cancelación, listener único, segundo plano, cambios de cuenta y confirmaciones concurrentes. Se mantienen las 40 de guardado y las 42 de Estadísticas. No se ejecutaron suites XCTest ni se consultó Firebase real; permisos, snapshots del SDK, animaciones y actualización entre iOS/Android quedan pendientes de prueba en iPhone con dos cuentas/dispositivos.

- El 8 de noviembre de 2026 compiló el guardado de votos con SDK 27.2 para iOS Simulator arm64, sin simulador ni Canvas. Un ejecutable temporal superó 40 comprobaciones con repositorios ficticios sobre validaciones, UID, recuperación, confirmación de guardado, error/reintento, duplicados, voto de otro dispositivo, plazo, cancelación y cambios de cuenta. Otro ejecutable mantuvo las 42 comprobaciones de Estadísticas tras ampliar el puerto. No se ejecutaron suites XCTest ni se escribieron datos reales en Firebase. Transacción, permisos, concurrencia real y prueba completa iOS/Android quedan pendientes con cuentas de prueba en iPhone.

## 🤖 Reglas de desarrollo

1. **Mantener la arquitectura hexagonal.** `Domain` y `Application` no deben importar Firebase, SwiftUI ni UIKit.
2. **Respetar la dirección de dependencias.** La presentación llama a casos de uso; los casos de uso dependen de protocolos del dominio; los adaptadores de infraestructura implementan esos protocolos.
3. **Mantener Firebase en infraestructura.** No usar `Auth.auth()` ni `Firestore.firestore()` directamente desde las vistas o los casos de uso.
4. **Gestionar el estado de interfaz en ViewModels.** Las vistas SwiftUI muestran el estado y envían acciones; los ViewModels coordinan tareas asíncronas y mensajes para la interfaz.
5. **Usar nombres de código en inglés.** Clases, propiedades, métodos y archivos siguen nomenclatura en inglés; los textos de la interfaz se muestran en español.
6. **Validar datos externos.** Comprobar campos y tipos al leer documentos de Firestore y traducir errores del SDK a errores entendibles por la aplicación.
7. **Componer dependencias en `Infrastructure/App/Composition`.** Evitar crear repositorios Firebase directamente desde una vista.

## Documentación compartida

Las guías y el contrato de datos están en el submódulo `shared-docs/`:

- [Guía común](shared-docs/agent-guides/common.md)
- [Guía iOS](shared-docs/agent-guides/ios.md)
- [Contrato de Firebase](shared-docs/architecture/firebase-data-contract.md)
- [Flujo de Git](shared-docs/development/git-workflow.md)

Al clonar este repositorio, incluye `--recurse-submodules`. Si ya lo has clonado, ejecuta:

```bash
git submodule update --init --recursive
```

El historial iOS se ha extraído de la rama `develop-ios` del repositorio original. El nuevo repositorio conserva sus commits de iOS con los autores, fechas y mensajes originales.

### Invitaciones por username — 11 de noviembre de 2026

Flujo alineado con Android `3b9e723`: **compartir enlace → abrir la app → buscar al usuario → enviar solicitud → aceptar**. Compartir solo lee el perfil propio mediante `GetUserProfileUseCase` y genera una URL; no crea documentos ni escribe amistades.

`FriendInvitationLink.shareURL(username:)` genera `https://adrianrobaina102.github.io/Caprichometro-Android/invite/?u={username}`: la misma página GitHub Pages que Android ya publica. `FriendInvitationShare.text` junta mensaje y enlace en un único texto para `UIActivityViewController`. La página intenta abrir `caprichometro://invite/{username}` y ofrece un botón de respaldo, compatible con ambas apps. Requiere la app instalada; funciona con Apple gratuita, sin Universal Links o instalación diferida.

`FriendInvitationRouter` conserva el username durante el login. `LoggedInView.onOpenURL` selecciona Inicio, abre `SearchUserView` y ejecuta la búsqueda. Admite path y alias `u`/`user`/`username`, HTTPS de GitHub Pages compartido con Android y enlaces anteriores de Firebase por compatibilidad. El envío sigue siendo manual con `SendFriendRequestUseCase` y su aceptación con `RespondToFriendRequestUseCase`; se conservan los bloqueos y el tratamiento de solicitudes existentes. Las versiones de búsqueda evitan resultados de enlaces anteriores.

Se retiran tokens, uso único, modelos/casos/repositorio de canje y pantalla de amistad automática. Los tokens pendientes locales se descartan. El parser rechaza los tokens anteriores y la colección antigua queda cerrada mediante reglas, manteniendo las demás colecciones. Los documentos previos no se borran. Los enlaces actuales se pueden reutilizar: abrirlos no envía solicitudes ni acepta amistades.

Verificación: app y target real compilados con `build-for-testing` para iOS Simulator arm64/SDK 27.2, sin simulador/Canvas. **95 XCTest superados** en macOS sobre los mismos fuentes puros: 84 anteriores, nueve de compartir/parser/router y dos de búsquedas concurrentes. Tres comprobaciones temporales de reglas en emulador verifican retirada del canje, rollback y continuidad de solicitud/aceptación manual. Se verifica que GitHub Pages responde correctamente y genera un scheme compatible con iOS. No se han enviado mensajes reales por WhatsApp ni solicitudes entre cuentas del usuario.
