# 04 · Tokens de diseño

Define colores, tipografías, espaciados, bordes y sombras para mantener la consistencia en toda la app.

## En Ordo

Todo vive en `app/lib/app/theme.dart`.

- **Colores:** `OrdoColors`. Los principales son `accent` (acción), `income` (dinero que entra), `expense` (problema), `warning`, `card`, `night` (fondo), `text`, `textMuted` y `textFaint`. Cada uno tiene valor claro y oscuro.
- **Tipografía:** Sora, con los estilos de `Theme.of(context).textTheme` o `sora()` para montos.
- **Espaciados:** `OrdoSpace`: 8, 16, 24 y 32.
- **Bordes:** `OrdoRadius`: `sm` 10, `md` 14, `lg` 20 y `full`.
- **Sombras:** ninguna en las tarjetas; la separación la da el color de fondo. Solo flotan los menús y las hojas.

No escribas colores hexadecimales fuera de ese archivo.
