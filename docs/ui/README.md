# Guía de UI de Ordo

Reglas para toda pantalla nueva o modificada, en teléfono y en Windows. Cada principio tiene su archivo, con lo que pide y dónde vive en el código.

1. [Estados de carga](01-estados-de-carga.md)
2. [Diseño responsive](02-diseno-responsive.md)
3. [Jerarquía visual](03-jerarquia-visual.md)
4. [Tokens de diseño](04-tokens-de-diseno.md)
5. [Consistencia entre componentes](05-consistencia-entre-componentes.md)
6. [Accesibilidad](06-accesibilidad.md)
7. [Estados de la interfaz](07-estados-de-la-interfaz.md)
8. [Estados de interacción](08-estados-de-interaccion.md)

## Antes de dar por terminada una pantalla

- [ ] Se ve bien a 375, 768 y 1280 px, sin palabras cortadas ni elementos a medias.
- [ ] Tiene una sola acción principal.
- [ ] Usa los tokens y componentes de `app/lib/app/`, sin colores sueltos.
- [ ] Funciona en claro y en oscuro.
- [ ] Muestra algo útil al cargar, sin datos y cuando falla.
- [ ] Se puede usar con teclado, y cada botón de solo ícono tiene nombre.
