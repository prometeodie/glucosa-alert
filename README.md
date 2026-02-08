# LibreLink Alarma (solo Android)

App Flutter que escucha notificaciones de **LibreLink** y, si contienen "glucosa" o "baja", hace sonar una alarma en el teléfono aunque esté en silencio o no molestar.

## Prerrequisitos y setup (PC nueva en Windows)

Esta sección es una guía paso a paso para poder **clonar este repo** en una PC sin herramientas y correrlo **en emulador (AVD API 36)** o **por USB debugging**.

### 1) Instalar herramientas base

- **Git** (para clonar el repo).
- **Cursor** para editar y debuguear.
- **Flutter SDK (Stable)** (instalarlo desde Cursor con la extensión oficial, ver abajo).
- **Android Studio** (incluye Android SDK/AVD Manager y el JDK embebido).

#### Instalar Flutter desde Cursor

Cursor es un editor compatible con extensiones de VS Code, así que el flujo oficial de Flutter funciona igual.

1. Abrí Cursor.
2. Instalá las extensiones oficiales:
   - **Flutter**
   - **Dart**
3. Abrí la paleta de comandos (Ctrl+Shift+P) y ejecutá:
   - `Flutter: New Project`
4. Cuando te pida ubicar el Flutter SDK, elegí:
   - **Download SDK**
5. Elegí una carpeta para instalar Flutter (ej. `C:\flutter\`), luego:
   - **Clone Flutter**
   - **Add SDK to PATH**
6. Si luego te vuelve a pedir el nombre del proyecto (por `Flutter: New Project`), presioná **Esc** para cancelar.
7. Cerrá y reabrí todas las terminales y reiniciá Cursor.
8. Verificá:

```powershell
flutter --version
flutter doctor -v
```

### 2) Instalar Android SDK/NDK requeridos por este repo

En Android Studio:

- **SDK Manager**
  - **SDK Platforms**: instalar **Android 16 / API 36** (al menos esa plataforma).
  - **SDK Tools**: instalar/confirmar:
    - Android SDK Platform-Tools (`adb`)
    - Android SDK Build-Tools
    - Android SDK Command-line Tools (latest)
    - Android Emulator
    - **NDK**: este proyecto está fijado a `29.0.14206865` (ver `android/gradle.properties`)
    - **CMake**

Configurar variables de entorno (Windows):

1. Crear `ANDROID_SDK_ROOT` con valor: `%LOCALAPPDATA%\Android\sdk`
2. Agregar a `PATH`: `%LOCALAPPDATA%\Android\sdk\platform-tools` (para `adb`)

Luego en PowerShell:

```powershell
flutter doctor --android-licenses
flutter doctor -v
```

En `flutter doctor --android-licenses`, aceptá **todas** las licencias.

### 3) Clonar el repo e instalar dependencias Flutter

```powershell
git clone <URL_DEL_REPO>
cd proto
flutter pub get
```

### 4) Correr en emulador (AVD API 36)

1. Android Studio → **Device Manager** → crear un AVD con **API 36** y arrancarlo.
2. Ver dispositivos y correr:

```powershell
flutter devices
flutter run
```

### 5) Correr por USB debugging (teléfono real)

1. En el teléfono: activar **Opciones de desarrollador** → **Depuración USB**.
2. Conectar por cable y aceptar el diálogo de huella RSA.
3. Verificar conexión:

```powershell
adb devices
flutter devices
flutter run
```

Si `adb devices` muestra `unauthorized`, desbloquea el teléfono y vuelve a aceptar la huella. Si no aparece nada, suele ser **cable/puerto/driver OEM**.

### 6) Verificación obligatoria de compilación (al cerrar un cambio)

```powershell
flutter analyze
flutter test
flutter build apk --debug
```

### Troubleshooting rápido

- **Error “NDK not configured…”**: instalar la versión exacta que pide el repo o alinear el valor de `android.ndkVersion` en `android/gradle.properties` con una carpeta real en:
  - `%LOCALAPPDATA%\Android\sdk\ndk\`
- **Error de `compileSdk` / plugins piden API 36**: asegurate de tener **API 36** instalada y que el proyecto compile con `compileSdk 36` (ver `android/app/build.gradle`).

## Requisitos (resumen)

- Flutter SDK (canal estable)
- Android: minSdk 24, targetSdk 36 (compileSdk 36)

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
