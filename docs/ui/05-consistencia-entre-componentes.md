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
| Un monto en texto | `moneyText(context, money)`, nunca `format` directo |

- Botones, campos, diálogos y hojas toman su estilo del tema; no lo repitas en la pantalla.
- Una página con dinero usa `ShellPage(amounts: true)`: trae el ojo que oculta los montos. Lo comprueba `app/test/app/privacy_test.dart`.
- Los avisos de Inicio (`features/insights`) dicen qué pasa y ofrecen una sola acción. Se ocultan uno por uno.
- Todo cambio visual se revisa en claro y en oscuro.
