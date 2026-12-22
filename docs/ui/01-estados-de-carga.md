# 01 · Estados de carga

Usa carga de esqueleto en lugar de espacios vacíos o de un spinner para todo. Así se entiende que el contenido está cargando y la experiencia mejora.

## En Ordo

- `SkeletonList` y `Skeleton` (`app/lib/app/ui/states.dart`) imitan la forma de lo que va a aparecer.
- Mientras carga, nunca muestres `L0.00`: parece un dato real.
- El spinner queda solo para una acción en curso dentro de un botón (guardar, entrar).
- Si el sistema pide reducir animaciones, el esqueleto se queda quieto.
