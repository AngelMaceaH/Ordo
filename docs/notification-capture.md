# Captura de notificaciones (Android)

```
App del banco ──notificación──▶ BankNotificationListener (Kotlin, funciona con Ordo cerrado)
                                   │ ¿app elegida por el usuario?  no ▶ se descarta sin leerla
                                   │ ¿código, clave o contraseña?  sí ▶ se descarta
                                   ▼
                          NotificationQueue (SQLite privada, sin copia de seguridad)
                                   │ al abrir Ordo, al volver a él y cada 2 min con conexión
                                   ▼
             Edge function ingest-notifications (JWT del usuario) ─▶ pipeline de captura
                                   ▼
                record_captured_transaction ─▶ "Por revisar"
```

- La captura ocurre siempre; **el envío ocurre cuando se abre Ordo** en el teléfono. Sin conexión, la cola espera.
- Al reconectarse, el lector revisa las notificaciones que siguen en pantalla, por si Samsung lo detuvo.
- iPhone no permite leer notificaciones y Windows no lo necesita: ahí la sección no aparece (`deviceNotificationsProvider` es null).

## Avisos en Windows

Con Ordo abierto en Windows, aunque esté minimizado, cada sincronización que trae movimientos por revisar muestra un aviso del sistema (`features/alerts`, `windows/runner/toast_alerts.cpp`). Un clic trae la ventana al frente en Inicio. Se apaga en Configuración ▸ Avisos en Windows. Lo que ya estaba en la PC al abrir no se avisa, y con los montos ocultos el aviso no muestra el monto. Con Ordo cerrado no hay avisos.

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
npx supabase db push
npx supabase functions deploy ingest-notifications
npx supabase functions deploy gmail-push
npx supabase functions deploy ingest-email
```

## Pruebas

```powershell
npx deno test supabase/functions/_shared/capture
Get-Content supabase/tests/notification_capture_test.sql | docker exec -i supabase_db_Ordo psql -U postgres -v ON_ERROR_STOP=1 -q
```
Desde `app/android`: `./gradlew :app:testDebugUnitTest`.
