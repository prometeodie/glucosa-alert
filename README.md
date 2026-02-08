# LibreLink Alarma (solo Android)

App Flutter que escucha notificaciones de **LibreLink** y, si contienen "glucosa" o "baja", hace sonar una alarma en el teléfono aunque esté en silencio o no molestar.

## Requisitos

- Flutter SDK (canal estable)
- Android: minSdk 24, targetSdk 34

## Cómo ejecutar

```bash
flutter pub get
flutter run
```

Para release (APK):

```bash
flutter build apk
```

El APK queda en `build/app/outputs/flutter-apk/app-release.apk`.

## Primer uso

1. **Acceso a notificaciones**: Al activar el switch "Encender", la app pedirá permiso para leer notificaciones. Hay que activar **"LibreLink Alarma"** (o el nombre del servicio de notificaciones) en Ajustes.
2. **Notificaciones de la app**: En Android 13+ se pedirá permiso para mostrar notificaciones (para la notificación "Desactivar alarma").
3. Deja el switch **Encender** para vigilar. Verás la notificación persistente "Vigilando LibreLink" mientras esté activo.

## Comportamiento

- **Encender**: inicia la vigilancia, servicio en primer plano y escucha de notificaciones de todas las apps.
- Si una notificación tiene en título o texto **"glucosa"** o **"baja"**: suena la alarma del sistema (tipo alarma, ignora silencio/no molestar) y se muestra una notificación con el botón **"Desactivar alarma"**.
- **Desactivar alarma**: desde la notificación (acción) o desde el botón en la app.
- **Apagar**: deja de vigilar y se detiene el servicio en primer plano.

## Nota

Para que la alarma funcione con la app en segundo plano, no conviene forzar el cierre de la app desde recientes. Si el sistema mata el proceso, al volver a abrir la app y tener el switch guardado como "Encender", la vigilancia se reanuda.
