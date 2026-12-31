# Actualizaciones en Windows

Ordo se actualiza solo en Windows, con el mismo aviso que en [Android](android-updates.md): lo ofrece en Inicio, y en Configuración > Versión se puede buscar a mano. Al aceptar, descarga la versión nueva, se cierra y se abre ya actualizada.

Solo se actualiza la app instalada con su ZIP. La que se abre desde `app/build` no busca versiones.

## Instalar en una PC

Hace falta una vez por PC. Se descomprime el ZIP y se abre `Instalar Ordo`. Sirve también encima de una versión anterior, incluida la 0.1.8 instalada a mano: conserva los datos y corrige el acceso directo y el inicio con Windows.

La app no está firmada, así que Windows puede advertirlo al instalarla.

## Publicar una versión

Desde la raíz del repo, con todo en Git:

```powershell
./tool/publish_windows.ps1 -Notes 'Lo nuevo, en una o dos frases.'
```

Compila, comprueba la versión, sube el ZIP a Supabase y lo anuncia. Con `-BuildOnly` no publica nada y deja la 0.1.9 en `app/build/windows`, para instalarla a mano. El ZIP que se publica es el mismo que sirve para instalar.

Windows y Android llevan cada uno su número y su tabla (`windows_releases` y `app_releases`): se publican por separado y ninguno ofrece el archivo del otro. No pueden compartir tabla, porque los teléfonos toman la fila más nueva sin mirar de qué sistema es.

Si una versión sale mal, se publica otra más nueva con el arreglo. Para dejar de ofrecerla mientras tanto, se borra su fila de `windows_releases`. En una PC también se puede instalar a mano el ZIP de una versión anterior.

## Cómo se instala

```
%LOCALAPPDATA%\Programs\Ordo
  ordo.exe     abre la versión más nueva; es lo que usan los accesos directos
  app-9\       una carpeta completa por versión
  app-10\
```

- Una actualización solo agrega una carpeta. La versión en uso no se toca.
- La carpeta se llena con el nombre `app-10.partial` y toma el definitivo cuando está completa. Si algo la interrumpe, se abre la versión de siempre.
- Si la versión nueva no llega a arrancar, `ordo.exe` abre la anterior. Si falla después no lo hace, porque los datos locales ya pueden tener el formato nuevo. Las anteriores se borran cuando la nueva ya abrió con la sesión iniciada.
- `ordo.exe` no cambia con las actualizaciones, solo al instalar el ZIP a mano.
- Los datos, la sesión y los ajustes están en otra carpeta, `%APPDATA%\com.ordo`.

## Seguridad

Igual que en Android: bucket privado, enlace que vence a los dos minutos, y tamaño y SHA-256 comparados con lo publicado antes de abrir el archivo. Al no estar firmada la app, esa comprobación es la única: quien pueda escribir en `windows_releases` y en el bucket puede instalar lo que quiera. Hoy solo puede el script de publicar.

## Código

- `app/lib/features/updates`, `app_updates.cpp` y `launcher.cpp` en `app/windows/runner`
- `supabase/migrations/20261231000000_windows_releases.sql`, con su prueba en `supabase/tests`
- `tool/publish_windows.ps1`, `tool/windows/Instalar Ordo.cmd`
