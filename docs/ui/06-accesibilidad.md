# 06 · Accesibilidad

No basta con que se vea bien: textos alternativos, botones con nombre accesible y un contraste que permita leer el contenido.

## En Ordo

- Todo botón de solo ícono lleva `tooltip`; es su nombre para el lector de pantalla.
- Las gráficas llevan `Semantics(label: ...)` con lo que dicen.
- El texto cumple contraste 4.5:1 en ambos modos. Lo comprueba `app/test/app/theme_contrast_test.dart`.
- El color nunca es la única señal: acompáñalo de texto, signo o ícono.
- Las áreas para tocar miden al menos 44 px.
- Las animaciones respetan la opción del sistema de reducirlas.
