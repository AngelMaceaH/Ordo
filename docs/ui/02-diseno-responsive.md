# 02 · Diseño responsive

La app se adapta a móvil, tablet y distintos tamaños de escritorio. No se limita a encoger la versión de escritorio.

## En Ordo

| Ancho | Navegación | Contenido |
|---|---|---|
| menos de 640 px | barra inferior con el botón + | una columna |
| 640 a 1099 px | barra lateral de íconos | una o dos columnas |
| 1100 px o más | barra lateral con nombres | dos o más columnas |

- Los cortes son `wideLayout` y `fullSideBar` (`app/lib/app/shell.dart`).
- Dentro de una página decide con `LayoutBuilder`, según el espacio real.
- Los montos se reducen (`FittedBox`) antes que cortarse.
- El contenido crece hasta `maxContentWidth` (Reportes, que es densa, hasta `maxReportWidth`). Desde tablet, Inicio suma cuentas, gastos, presupuesto y metas; en el teléfono queda corto.
