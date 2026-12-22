# 05 · Consistencia entre componentes

Botones, tarjetas, campos y modales usan el mismo lenguaje visual. El modo oscuro también está bien definido.

## En Ordo

| Para | Usa |
|---|---|
| Página | `ShellPage`, con `tabs` si la sección tiene varias vistas |
| Tarjeta | `GlassCard` y `CardHeader` |
| Cifras | `KpiGrid` con `StatTile` |
| Opciones cortas | `SegmentedTabs` |
| Etiqueta | `GlassPill` |
| Ícono de una fila | `IconTile` |
| Lista de filas | `RowGroup` con `ListRow` |

- Botones, campos, diálogos y hojas toman su estilo del tema; no lo repitas en la pantalla.
- Todo cambio visual se revisa en claro y en oscuro.
