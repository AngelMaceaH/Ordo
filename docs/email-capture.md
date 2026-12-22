# Captura automática por correo

En Android también se capturan las notificaciones de las apps de banco: ver [notification-capture.md](notification-capture.md).

## Cómo funciona

```
Banco ──correo──▶ tu Gmail ──filtro "Reenviar a"──▶ ordo+<alias>@<bandeja Ordo>
                                                         │
                         Gmail API (solo lectura) + Pub/Sub push
                                                         ▼
                       Edge function gmail-push ─▶ pipeline de captura
                          1. alias ─▶ usuario (capture_aliases)
                          2. parser del banco ─▶ parser genérico ─▶ IA (Claude)
                          3. transactions (status pending_review) + raw_captures
                                                         ▼
                 App: "Por revisar" ─▶ Confirmar (+5 XP) / Descartar
```

- Idempotente: el id del mensaje de Gmail es la clave (`raw_captures` y `transactions.external_ref`). Reprocesar o recibir el mismo push dos veces no duplica nada.
- Alias desconocido: el correo se guarda sin usuario y no crea movimientos.
- Seguridad: cualquiera podría escribir a `ordo+alias@`, por eso todo lo capturado entra como `pending_review` y solo cuenta cuando el usuario lo confirma.
- Plan B: `ingest-email` recibe el mismo correo como JSON (webhook de un proveedor de inbound email o pruebas locales).

## Configuración (una sola vez)

### 1. Bandeja de Ordo
1. Crea una cuenta de Gmail dedicada, por ejemplo `ordo.aapp@gmail.com` (ya creada). Esa es `CAPTURE_INBOX_ADDRESS`.
2. Cada usuario elige su alias en la app (Captura automática) y crea en su Gmail una dirección de reenvío más un filtro con el remitente de su banco.
3. Gmail envía un código de confirmación a la bandeja de Ordo cuando alguien agrega la dirección de reenvío. Ábrelo en esa cuenta y pásale el código al usuario.

### 2. Google Cloud
1. Crea un proyecto en https://console.cloud.google.com y habilita la **Gmail API** y **Cloud Pub/Sub**.
2. Pantalla de consentimiento OAuth: tipo *External*, agrega la cuenta de Ordo como usuario de prueba y el scope `https://www.googleapis.com/auth/gmail.readonly`.
3. Credenciales ▸ ID de cliente OAuth tipo *Aplicación web*, con redirect `https://developers.google.com/oauthplayground`. Guarda el `client_id` y el `client_secret`.
4. Refresh token: en https://developers.google.com/oauthplayground, en ⚙️, activa "Use your own OAuth credentials", autoriza `gmail.readonly` **con la cuenta de Ordo** e intercambia el código. Copia el `refresh_token`.
   - Mientras la app OAuth esté en modo *Testing*, Google vence el refresh token a los 7 días. Publica la app (no requiere verificación para un solo usuario de prueba con scope readonly propio) o renueva el token.
5. Pub/Sub: crea el tema `ordo-gmail` y dale el rol **Pub/Sub Publisher** a `gmail-api-push@system.gserviceaccount.com` en ese tema.
6. Crea una suscripción **Push** al tema con este endpoint:
   `https://<project-ref>.supabase.co/functions/v1/gmail-push?token=<GMAIL_PUSH_TOKEN>`

### 3. Supabase (proyecto en la nube)
```powershell
npx supabase link --project-ref <project-ref>
npx supabase db push
npx supabase secrets set CAPTURE_INBOX_ADDRESS=ordo.aapp@gmail.com GMAIL_CLIENT_ID=... GMAIL_CLIENT_SECRET=... GMAIL_REFRESH_TOKEN=... GMAIL_PUBSUB_TOPIC=projects/<gcp-project>/topics/ordo-gmail GMAIL_PUSH_TOKEN=<aleatorio-largo> CAPTURE_WEBHOOK_SECRET=<aleatorio-largo> ANTHROPIC_API_KEY=<opcional>
npx supabase functions deploy gmail-push
npx supabase functions deploy ingest-email
```
Inicia el watch de Gmail (y renuévalo a diario, porque Gmail lo vence a los 7 días):
```powershell
curl.exe -X POST "https://<project-ref>.supabase.co/functions/v1/gmail-push?token=<GMAIL_PUSH_TOKEN>&action=renew-watch"
```
Para renovarlo a diario, programa esa llamada con `pg_cron` + `pg_net` en Supabase, o con cualquier cron externo.

### Secrets

| Nombre | Para qué |
|---|---|
| `CAPTURE_INBOX_ADDRESS` | Bandeja base; los alias son `local+alias@dominio` |
| `GMAIL_CLIENT_ID`, `GMAIL_CLIENT_SECRET`, `GMAIL_REFRESH_TOKEN` | Acceso de solo lectura a la bandeja de Ordo |
| `GMAIL_PUBSUB_TOPIC` | `projects/<gcp>/topics/ordo-gmail` |
| `GMAIL_PUSH_TOKEN` | Secreto en la URL del push de Pub/Sub |
| `CAPTURE_WEBHOOK_SECRET` | Header `x-ordo-capture-secret` de `ingest-email` |
| `ANTHROPIC_API_KEY` | Opcional. Respaldo con IA cuando ningún parser entiende el correo |
| `CAPTURE_UTC_OFFSET_MINUTES` | Opcional. Zona de las fechas de los bancos (por defecto `-360`, Honduras) |

La app necesita `--dart-define=CAPTURE_INBOX_ADDRESS=ordo.aapp@gmail.com` para mostrar la dirección completa.

## Bancos soportados

| Banco | Remitente | Qué se captura |
|---|---|---|
| BAC Credomatic | `baccredomatic.com` | Compras con tarjeta (comercio, monto, hora, últimos 4). Rechazadas se ignoran |
| Banpaís | `banpais.hn` | Débitos y créditos a cuenta (ACH, etc.), beneficiario como comercio |
| Cooperativa ELGA | `coopelga.hn` | Comprobantes de compra/transferencia. No traen la tarjeta |
| Ficohsa | `ficohsa.com` | Transferencias entre cuentas propias se ignoran; lo demás va al parser genérico |
| Kash | `kashlatam.com` | El recibo es el registro de la transferencia; se ignora el cargo "KASH" del banco que paga |

Los fixtures (`fixtures/banks.ts`) se reconstruyeron desde capturas de pantalla. Cuando haya correos originales (Gmail ▸ ⋮ ▸ "Mostrar original", anonimizados), reemplázalos para validar el HTML real.

## Agregar el parser de un banco

1. Consigue 3 a 5 correos reales del banco (compra, retiro, depósito) y **anonimízalos**: cambia nombres, los últimos 4 dígitos y los montos si quieres.
2. Ponlos como fixtures en `supabase/functions/_shared/capture/` y escribe `parsers/<banco>.ts` siguiendo `generic.ts`.
3. Regístralo en `parsers/registry.ts` con los dominios del remitente.
4. `npx deno test supabase/functions/_shared/capture`

## Desarrollo local

```powershell
npx supabase start
npx supabase functions serve --env-file <archivo-fuera-del-repo>.env
```
Luego envía un correo de prueba a `ingest-email` con el header `x-ordo-capture-secret`; el formato está en `functions/ingest-email/index.ts`.
