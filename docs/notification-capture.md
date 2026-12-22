# Captura de notificaciones (Android)

```
App del banco ──notificación──▶ BankNotificationListener (Kotlin, funciona con Ordo cerrado)
                                   │ ¿app elegida por el usuario?  no ▶ se descarta sin leerla
                                   │ ¿código, clave o contraseña?  sí ▶ se descarta
                                   ▼
                          NotificationQueue (SQLite privada, sin copia de seguridad)
                                   │ UploadJob con Ordo cerrado; la app, cuando está abierta
                                   ▼
             Edge function ingest-notifications (clave del teléfono o JWT) ─▶ pipeline de captura
                                   ▼
                record_captured_transaction ─▶ "Por revisar"
```

- La captura y el envío funcionan con Ordo cerrado. Sin conexión, la cola espera y Android la envía cuando vuelve. Con la batería restringida puede tardar más.
- Para enviar solo, el teléfono usa una **clave propia** que solo permite agregar notificaciones de ese usuario (`create_capture_device`; el servidor guarda el hash y acepta las 5 más nuevas). La app la pide al elegir la primera app de banco. Se borra del teléfono al cerrar sesión, o si el servidor la rechaza; la app pide otra al abrirse.
- Al reconectarse, el lector revisa las notificaciones que siguen en pantalla, por si Samsung lo detuvo.
- iPhone no permite leer notificaciones y Windows no lo necesita: ahí la sección no aparece (`deviceNotificationsProvider` es null).

## Avisos en Windows

Con Ordo abierto en Windows, aunque esté minimizado, cada sincronización que trae movimientos por revisar muestra un aviso del sistema (`features/alerts`, `windows/runner/toast_alerts.cpp`). Un clic trae la ventana al frente en Inicio. Si es uno solo, el aviso trae botones para confirmarlo o descartarlo sin abrir la ventana (una transferencia sin cuenta de destino no). Se apaga en Configuración ▸ Avisos en Windows. Lo que ya estaba en la PC al abrir no se avisa, y con los montos ocultos el aviso no muestra el monto.

Al cerrar la ventana, Ordo sigue junto al reloj (`window_presence.cpp`) y sigue avisando; se cierra del todo con clic derecho en el ícono ▸ Salir. Hay que hacerlo antes de recompilar, porque el `.exe` queda en uso. Abrirlo otra vez muestra el que ya está corriendo. Iniciar con Windows es opcional y usa el `.exe` desde el que se activó. Las builds de debug y release cuentan como apps distintas.

## Categoría sugerida

Un movimiento capturado llega con la categoría más usada en los últimos 5 movimientos confirmados de ese comercio (`suggest_category`). Se ve en "Por revisar" y se puede cambiar antes de confirmar.

## Un movimiento, dos avisos

`record_captured_transaction` empareja correo y notificación de la misma compra, en cualquier orden, dentro de un candado por usuario.

- Deben coincidir monto, moneda, dirección, banco y cuenta (o tarjeta), si ambos la traen.
- Deben estar a menos de 15 minutos, o a menos de un día si el comercio es el mismo (teléfono apagado).
- El emparejamiento es **uno a uno**: un movimiento acepta un solo aviso por fuente. Dos compras iguales avisadas por ambas fuentes quedan como dos.
- Ante la duda crea un segundo pendiente, que se ve y se descarta. Límite conocido: si de dos compras iguales y cercanas solo llegó el correo de una y la notificación de la otra, se unen.
- Se compara contra lo que dijo cada aviso (`raw_captures`), no contra el movimiento, que el usuario puede haber editado o descartado.

## Formatos

Todavía no hay muestras reales. Los avisos de los bancos pasan por los parsers del correo y el genérico; lo que nadie entiende queda como `unparsed` en `raw_captures`, visible en Configuración ▸ Notificaciones del banco ▸ Últimas leídas, con botón para copiar el texto. Los de **Kash** nunca se interpretan hasta tener muestras, porque sin el destinatario un envío entre cuentas propias contaría como gasto; su correo lo sigue registrando.

Para agregar un formato: copia el texto, anonimízalo, agrégalo a `notifications_test.ts` y ajusta el parser del banco o `notificationParsersFor`.

## Publicar

En este orden, porque las funciones usan la migración:

```powershell
npx supabase db push --remote
npx supabase functions deploy ingest-notifications
npx supabase functions deploy gmail-push
npx supabase functions deploy ingest-email
```

## Pruebas

```powershell
npx deno test supabase/functions/_shared/capture
Get-Content supabase/tests/notification_capture_test.sql | docker exec -i supabase_db_Ordo psql -U postgres -v ON_ERROR_STOP=1 -q
Get-Content supabase/tests/background_capture_test.sql | docker exec -i supabase_db_Ordo psql -U postgres -v ON_ERROR_STOP=1 -q
```
Desde `app/android`: `./gradlew :app:testDebugUnitTest`.
