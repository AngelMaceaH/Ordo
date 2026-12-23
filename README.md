# Ordo

Organizador personal de vida con un toque gamificado. Tres módulos, cada uno con su color: Control Monetario (con captura automática de gastos), Bienestar (hábitos, rutina de ejercicios con calendario, sueño, agua y comida, peso y ánimo) y Recompensas (nivel y premios que se canjean con el XP ganado en los otros dos).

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

```powershell
./tool/publish_android.ps1 -Notes 'Lo nuevo de esta versión.'
```

Compila la app y la publica; los teléfonos que ya la tienen ofrecen actualizarse. La primera vez se instala a mano el APK que queda en `app/build/app/outputs/flutter-apk/app-release.apk`. La firma, la seguridad y los detalles están en [docs/android-updates.md](docs/android-updates.md).

Para regenerar los íconos desde `branding/`: `python tool/make_icons.py`.

## Git

Ramas de feature desde `develop` con el nombre `FEAT/<feature>`. Se integran en `develop` manualmente.
