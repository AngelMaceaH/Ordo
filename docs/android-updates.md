# Actualizaciones en Android

Ordo se actualiza solo, sin pasar el APK a mano. Al abrirse, y al volver a ella cada tres horas como mínimo, busca si hay una versión nueva. Si la hay, la ofrece en Inicio; en Configuración > Versión se puede buscar a mano.

## Publicar una versión

Desde la raíz del repo, con todo en Git:

```powershell
./tool/publish_android.ps1 -Notes 'Lo nuevo, en una o dos frases.'
```

Compila, comprueba la firma y la versión, sube el APK a Supabase y lo anuncia. Las notas se muestran en el aviso. Con `-BuildOnly` no publica nada. Usa la sesión de la CLI de Supabase de esta PC y su proyecto enlazado.

Solo sirve para teléfonos de 64 bits (arm64): con todas las arquitecturas el APK pasa de los 50 MB que admite el plan gratuito de Supabase.

El número de versión lo pone el script: uno más que el último publicado. Un `flutter build apk` a mano es siempre la versión 1, y Android no la instala encima de una mayor.

Si una versión sale mal, no se puede volver atrás en los teléfonos: se publica otra más nueva con el arreglo. Para dejar de ofrecerla mientras tanto, se borra su fila de `app_releases`.

## La llave de firma

Android solo actualiza si el APK está firmado con la misma llave que la app instalada. Hoy es la llave de depuración de esta PC, `%USERPROFILE%\.android\debug.keystore`; el script guarda su huella y se niega a publicar con otra.

**Si esa llave se pierde, hay que desinstalar Ordo en cada teléfono para volver a instalarlo**, y se pierde lo que no se haya sincronizado, los ajustes del teléfono y el acceso a notificaciones. Guarda una copia fuera de la PC. Nunca va en Git. Su contraseña es pública, así que quien tenga el archivo puede firmar como Ordo.

## Seguridad

- El APK está en el bucket privado `app-releases`: solo lo baja quien tiene sesión en Ordo, por HTTPS y con un enlace que vence a los dos minutos. Cualquiera puede crear una cuenta, así que el APK no debe llevar secretos.
- La app no puede escribir en `app_releases` ni en el bucket.
- Ordo compara el tamaño y el SHA-256 con lo publicado, sobre los mismos bytes que instala. Android rechaza otra app, una versión anterior u otra firma.

## Al actualizar

- Los datos, los ajustes y los permisos se conservan. Android cierra Ordo y hay que abrirla de nuevo.
- La primera vez Android pide permitir que Ordo instale apps. Después puede preguntar en cada versión o instalar directo; lo decide Android.
- El aviso espera si la app está bloqueada, si hay una ventana o el teclado abierto, o si toca ver el cierre del mes. "Más tarde" lo calla un día.
- Play Protect puede proponer analizar la app antes de instalarla (visto en el emulador, Android 17). Play Protect o el Bloqueador automático de Samsung también pueden impedirlo. La versión instalada sigue funcionando.

## Código

- `app/lib/features/updates`, `UpdateChannelHandler.kt`
- `supabase/migrations/20261222050000_app_releases.sql`, con su prueba en `supabase/tests`
- `tool/publish_android.ps1`
