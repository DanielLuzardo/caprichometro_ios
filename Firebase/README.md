# Reglas conservadas de Firebase

La web de invitaciones ya utiliza **GitHub Pages**, compartida con Android:

`https://adrianrobaina102.github.io/Caprichometro-Android/invite/?u={username}`

La página se mantiene en la publicación de Pages del repositorio Android. No se copia ni se publica desde iOS; cambios de dominio, ruta o scheme deben coordinarse entre ambos equipos. El enlace abre la búsqueda y deja solicitud/aceptación manuales.

Esta carpeta conserva únicamente el snapshot de reglas, su configuración y el emulador. No contiene página ni configuración Hosting. El antiguo sitio Firebase sigue disponible para enlaces ya compartidos, pero los nuevos usan GitHub Pages.

## Retirada del canje automático anterior

`firestore.rules` conserva los permisos anteriores de las demás colecciones y deniega la colección retirada `friendInvitations`. Los clientes antiguos no pueden completar su transacción de canje. No se borran documentos ni se endurecen los demás flujos.

Las invitaciones actuales no usan esa colección. Las solicitudes siguen en `friendships` con `pending` y aceptación/rechazo manuales. Antes de publicar reglas, compara con consola para conservar cambios del compañero.

```bash
cd Firebase
firebase deploy --only firestore:rules --project caprichometro-7b290 --config firebase.json
```

Este cambio de URL no requiere desplegar nada en Firebase ni modificar sus datos.
