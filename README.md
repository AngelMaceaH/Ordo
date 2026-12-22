# Ordo

Organizador personal de vida con un toque gamificado. v1: finanzas con captura automática de gastos + XP, niveles y rachas.

## Estructura

```
app/        Flutter (Windows, Android, iOS)
  lib/
    app/        Shell: tema, router, raíz de la app
    core/       Código transversal (config, Money, ...)
    features/   Un módulo por feature, en capas Clean Architecture:
      <feature>/domain/        Entidades y puertos. Dart puro, sin Flutter ni Supabase.
      <feature>/data/          Implementaciones (Drift local + sync con Supabase)
      <feature>/presentation/  Widgets y providers de Riverpod
supabase/   Migraciones SQL (Postgres + RLS) y edge functions
```

Reglas:
- El dinero siempre es entero en unidades menores (`Money`, `amount_minor bigint`) + código ISO 4217. Nunca `double`.
- Toda tabla de usuario tiene RLS limitado a `auth.uid()`.
- El XP solo se otorga en el servidor (triggers); el cliente solo lee.

La interfaz sigue la guía de [docs/ui](docs/ui/README.md).

## Desarrollo

Requisitos: Flutter stable, Docker Desktop (para Supabase local), Node (CLI de Supabase vía `npx`).

```powershell
npx supabase start          # Postgres + Auth locales, aplica supabase/migrations
cd app
flutter run -d windows --dart-define-from-file=env/local.json
flutter analyze
flutter test
```

Copia `app/env/example.json` a `app/env/local.json` y rellena las claves que muestra `npx supabase status`.

## Instalar una versión

Las builds de release necesitan las mismas claves que `flutter run`: `--dart-define-from-file=env/local.json` o las `--dart-define` sueltas (`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `CAPTURE_INBOX_ADDRESS`). Sin ellas la app instalada no se conecta.

**Windows**

```powershell
cd app
flutter build windows --release --dart-define-from-file=env/local.json
```

La app queda en `app/build/windows/x64/runner/Release/`. Copia esa carpeta completa (por ejemplo a `%LOCALAPPDATA%\Programs\Ordo`) y crea un acceso directo a `ordo.exe`. El `.exe` necesita los `.dll` y la carpeta `data` que están a su lado.

**Android**

Crea una sola vez tu llave de firma y guárdala fuera del repo. Todas las actualizaciones deben firmarse con la misma llave.

```powershell
keytool -genkey -v -keystore $env:USERPROFILE\ordo-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias ordo
```

Luego crea `app/android/key.properties` (Git lo ignora):

```properties
storeFile=C:/Users/<tu usuario>/ordo-release.jks
storePassword=<tu contraseña>
keyAlias=ordo
keyPassword=<tu contraseña>
```

```powershell
cd app
flutter build apk --release --dart-define-from-file=env/local.json
```

El APK queda en `app/build/app/outputs/flutter-apk/app-release.apk`. Pásalo al teléfono y ábrelo; Android pedirá permitir apps de origen desconocido. Sin `key.properties` el APK se firma con la llave de depuración de esta PC, que sirve para probar.

Para regenerar los íconos desde `branding/`: `python tool/make_icons.py`.

## Git

Ramas de feature desde `develop` con el nombre `FEAT/<feature>`. Se integran en `develop` manualmente.
