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

## Git

Ramas de feature desde `develop` con el nombre `FEAT/<feature>`. Se integran en `develop` manualmente.
