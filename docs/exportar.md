# Exportar Ravens Region

El proyecto ya trae los ajustes de exportación en `export_presets.cfg`, con dos
configuraciones: **Windows** y **Android**. Lo que falta es instalar en la PC las
herramientas que Godot necesita para empaquetar. Eso se hace una sola vez.

Los nombres de menú están en inglés y entre paréntesis en español, según el
idioma del editor.

## 1. Plantillas de exportación (Windows y Android)

1. Abrir el proyecto con Godot 4.8 .NET.
2. Menú **Editor > Manage Export Templates** (Editor > Administrar plantillas de exportación).
3. Pulsar **Download and Install** (Descargar e instalar).

El editor descarga las plantillas que corresponden a su versión exacta (4.8 .NET).
Son unos cientos de MB.

## 2. Exportar para Windows

1. Menú **Project > Export** (Proyecto > Exportar).
2. Elegir la configuración **Windows**.
3. Pulsar **Export Project** (Exportar proyecto). La ruta propuesta es
   `build/windows/RavensRegion.exe`, que está fuera de git.

El juego queda en un solo `.exe` (el `.pck` va incluido) y lleva el ícono del cuervo.
Con la exportación de depuración también se genera un `.console.exe` que muestra
los mensajes de error.

## 3. Exportar para Android

### Java y SDK de Android

Godot 4.8 los instala solo:

1. Menú **Project > Export** y elegir la configuración **Android**.
2. Si falta algo, abajo aparece un aviso con el botón **Setup Android Build**.
3. Pulsarlo y aceptar. Descarga el JDK 17 (Eclipse Temurin) y el SDK de Android
   (platform-tools, build-tools 36.1.0, platform android-36 y cmdline-tools), y
   guarda las rutas en la configuración del editor.

Si ya hay un JDK 17 o el SDK de Android instalados, también se pueden indicar a
mano en **Editor > Editor Settings > Export > Android** (`Java SDK Path` y
`Android SDK Path`).

### Firmar

- **Depuración:** el editor crea solo un `debug.keystore` la primera vez. No hay
  que hacer nada para instalar el juego en un teléfono propio.
- **Publicar (release):** hace falta una llave propia. Se crea una vez con el
  `keytool` del JDK:

  ```
  keytool -genkeypair -v -keystore ravens-region.keystore -alias ravensregion -keyalg RSA -keysize 2048 -validity 10000
  ```

  Luego, en la configuración **Android**, completar `Keystore > Release`,
  `Release User` (el alias) y `Release Password`. Godot guarda esos datos en
  `.godot/export_credentials.cfg`, que no se sube a git. **No subir el archivo
  `.keystore` al repositorio** y guardar una copia de respaldo: sin él no se
  pueden publicar actualizaciones.

### Generar el APK

1. En **Project > Export**, configuración **Android**, pulsar **Export Project**.
2. Desmarcar la casilla **Export With Debug** si es para publicar.
3. El APK queda en `build/android/RavensRegion.apk`.

Para probar directo en un teléfono: activar la depuración USB en el teléfono,
conectarlo y pulsar el ícono de Android que aparece arriba a la derecha del editor.

### Qué está configurado

| Ajuste | Valor |
|---|---|
| Paquete | `com.danieltcc.ravensregion` |
| Versión | 0.1.0 (código 1) |
| Arquitectura | arm64-v8a (todos los teléfonos actuales) |
| Orientación | horizontal o vertical, según cómo se sostenga el teléfono |
| Pantalla | inmersiva (sin barras del sistema) |
| Permisos | ninguno |
| Texturas | ETC2/ASTC activado en el proyecto |
| Botón atrás | abre el menú de pausa (no cierra el juego) |

En el teléfono la interfaz usa botones y letras más grandes para tocar con el
dedo. En vertical, la fecha y el menú van en una franja arriba, el estado del
cuervo, la velocidad y las herramientas van en otra franja abajo, y el mapa ocupa
el espacio del medio. Todo esto vive en la rama `android` (`src/core/screen.gd`
y `main.gd::_layout()`).

Para cada versión nueva que se publique hay que subir `version/code` en 1 y
cambiar `version/name`.

## Íconos

Los íconos están en `assets/icons/`:

| Archivo | Uso | Tamaño |
|---|---|---|
| `icon.png` | ventana y `.exe` de Windows | 256x256 |
| `android_192.png` | ícono clásico de Android | 192x192 |
| `android_foreground_432.png` | ícono adaptable, primer plano (transparente) | 432x432 |
| `android_background_432.png` | ícono adaptable, fondo | 432x432 |

Se pueden reemplazar por otros con el mismo nombre y tamaño.
