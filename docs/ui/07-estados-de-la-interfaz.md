# 07 · Estados de la interfaz

Define qué ocurre cuando no hay datos, cuando algo falla y cuando una acción se completa. No diseñes solo el estado ideal.

## En Ordo

- **Vacío:** `StateView.empty` dice qué falta y ofrece crearlo.
- **Error:** `StateView.error` dice qué pasó en palabras simples y ofrece Reintentar.
- **Listo:** un aviso breve (`SnackBar`) confirma la acción; si se borró algo, con Deshacer.
- **Sin conexión:** los datos están en el dispositivo, así que la app sigue funcionando y solo avisa.
