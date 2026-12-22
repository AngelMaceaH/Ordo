# 08 · Estados de interacción

Botones, enlaces, campos y menús necesitan estados hover, focus, active y disabled cuando correspondan.

## En Ordo

- El tema define los cuatro para botones y campos.
- Para algo propio que se toca usa `InkWell`, no `GestureDetector`: así recibe foco, hover y teclado.
- El foco del teclado siempre se ve.
- Nada debe depender solo del hover: en el teléfono no existe.
