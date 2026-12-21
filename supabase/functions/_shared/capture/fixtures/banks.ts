// HTML reconstructed from screenshots of real notifications, with personal
// data changed (names, account numbers, references). The markup is an
// approximation; replace with the original HTML ("Mostrar original" in
// Gmail, anonymized) when available.

export const BAC_PURCHASE = {
  from: "notificacion_hn@baccredomatic.com",
  subject: "BAC Credomatic Informa",
  html: `<table><tr><td><h2>BAC Credomatic Informa:</h2></td></tr>
<tr><td><h1>VISA 1111</h1></td></tr>
<tr><td><p>Estimado cliente, notificamos que se ha realizado la siguiente transacción con su tarjeta. A continuación el detalle de la misma.</p></td></tr>
<tr><td><p>Detalles del movimiento:</p></td></tr>
<tr><td><table>
<tr><td>Comercio</td><td>Monto</td><td>Horario</td></tr>
<tr><td>PULPERIA EJEMPLO</td><td>L 106</td><td>2026/12/19-18:43:59</td></tr>
</table></td></tr>
<tr><td><table>
<tr><td>Tipo de compra</td><td>Estado</td></tr>
<tr><td>Tarjeta Presente</td><td>Aprobada</td></tr>
</table></td></tr></table>`,
};

export const ELGA_PURCHASE = {
  from: "NOTIFICACION ELGA <notificaciones@coopelga.hn>",
  subject: "NOTIFICACIÓN DE TRANSFERENCIA",
  html: `<div><h2>COOPERATIVA ELGA</h2><h3>COMPROBANTE ELECTRONICO DE TRANSFERENCIA</h3></div>
<table><tr><td></td><td>20/12/2026 09:54:32</td></tr></table>
<p>Estimado Sr(a). Por este medio se le notifica el comprobante de transferencia.</p>
<table>
<tr><td><b>TIPO</b></td><td>TRANSACCI&Oacute;N COMPRA</td></tr>
<tr><td><b>COMERCIO</b></td><td>KASH HNusuario1 Kash TEGUCIGALPA HND</td></tr>
<tr><td><b>MONTO</b></td><td>L6,000.00</td></tr>
<tr><td><b>ESTADO</b></td><td>APROBADO</td></tr>
<tr><td><b>ID TRANSACCI&Oacute;N</b></td><td>100001</td></tr>
<tr><td><b>FECHA Y HORA</b></td><td>20/12/2026 09:54:22</td></tr>
</table>`,
};

export const KASH_TRANSFER = {
  from: "no-reply@kashlatam.com",
  subject: "¡Tu transacción fue realizada correctamente!",
  html: `<h1>¡Transferencia realizada, Usuario!</h1><p>MONTO TRANSFERIDO</p><p>L6000</p>
<p>Nº de referencia: 5NTwAP</p>
<table><tr><td>Fecha y hora</td><td><b>20/12/2026</b><br>09:54 am</td></tr>
<tr><td>Destinatario</td><td><b>Usuario Ejemplo</b><br>#usuario2</td></tr>
<tr><td>Método de pago</td><td><b>Tarjeta ****6219</b><br>ELGA</td></tr></table>`,
};

export const KASH_TO_OTHER = {
  from: "no-reply@kashlatam.com",
  subject: "¡Tu transacción fue realizada correctamente!",
  html: `<h1>¡Transferencia realizada, Usuario!</h1><p>MONTO TRANSFERIDO</p><p>L240</p>
<table><tr><td>Fecha y hora</td><td><b>16/10/2026</b><br>08:37 pm</td></tr>
<tr><td>Destinatario</td><td><b>Hermana Ejemplo</b><br>#hermana</td></tr>
<tr><td>Método de pago</td><td><b>Tarjeta ****5030</b><br>BAC CREDOMATIC</td></tr></table>`,
};

export const BANPAIS_ACH = {
  from: "bpenlinea@banpais.hn",
  subject: "BP en Línea te informa: Transferencia ACH.",
  html: `<p>Estimado(a) Cliente</p>
<p>Te notificamos que se ha realizado un débito a tu cuenta <b>200000002222</b> por concepto de <b>Transferencias ACH</b> por medio de tu Banca en Línea. A continuación, te compartimos el detalle de la misma:</p>
<ul><li><b>Referencia:</b> 10000001</li>
<li><b>Fecha y Hora:</b> 03/12/2026 09:01:44</li>
<li><b>Monto:</b> 2,960.00</li>
<li><b>Banco destino:</b> BANCO ATLANTIDA</li>
<li><b>Beneficiario:</b> Persona Ejemplo</li></ul>
<p>Recuerda que Banpaís nunca solicitará tus datos personales ni contraseñas por mensajes de texto, WhatsApp o llamadas.</p>`,
};

export const FICOHSA_OWN_TRANSFER = {
  from: "Ficohsa te Informa <interbanca@ficohsa.com>",
  subject: "Aviso de Transferencia entre Cuentas propias",
  html: `<h3>Aviso de Transferencia entre Cuentas propias</h3>
<h4>Cuenta Origen</h4><table><tr><td>Número de cuenta:</td><td>XXXXXXX1234</td></tr><tr><td>Moneda:</td><td>HNL</td></tr></table>
<h4>Cuenta Destino</h4><table><tr><td>Número de cuenta:</td><td>XXXXXXX5678</td></tr><tr><td>Moneda:</td><td>HNL</td></tr></table>
<h4>Datos de la operación</h4><table><tr><td>Monto:</td><td>HNL 3,000.00</td></tr><tr><td>Fecha:</td><td>10/12/2026</td></tr></table>
<h4>Resultado</h4><table><tr><td>Estado:</td><td>Procesada</td></tr></table>`,
};

/** Plain-text part of a real BAC notice, forwarded from Gmail (anonymized). */
export const BAC_PURCHASE_FORWARDED_TEXT = {
  from: "Usuario <usuario@gmail.com>",
  subject: "Fwd: BAC Credomatic Informa",
  text: `---------- Forwarded message ---------
De: <notificacion_hn@baccredomatic.com>
Date: sáb, 19 dic 2026 a las 18:44
Subject: BAC Credomatic Informa
[image: Logo BAC Credomatic]
BAC Credomatic Informa:
*VISA* *1111*
Estimado cliente, notificamos que se ha realizado la siguiente transacción
con su tarjeta. A continuación el detalle de la misma.
*Detalles del movimiento:*
*Comercio*
*Monto*
PULPERIA EJEMPLO
L 106
*Horario*
2026/12/19-18:43:59
*Tipo de compra*
*Estado*
Tarjeta Presente
Aprobada
Para consultas o dudas sobre esta transacción, escríbenos a WhatsApp`,
};

// Real security notices (personal data changed): they carry no movement.
export const FICOHSA_LOGIN = {
  from: "interbanca@ficohsa.com",
  subject: "Advertencia de inicio de sesión",
  html: `<p>Notificación de inicio de sesión</p>
<p>Nombre:</p><p>CLIENTE</p><p>Apellido:</p><p>EJEMPLO</p>
<p>Hora de inicio de sesión:</p><p>20/12/2026 19:44:27</p>
<p>IP de último acceso:</p><p>192.0.2.10</p>
<p>País:</p><p>Honduras</p>
<p>Recuerde que Ficohsa no solicita datos personales ni credenciales de acceso a Interbanca por mensaje de texto, llamadas o WhatsApp.</p>
<p>Nota: Este e-mail es generado de manera automática, por favor no responda a este mensaje.</p>`,
};

export const BANPAIS_PASSWORD = {
  from: "bpenlinea@banpais.hn",
  subject: "BP en Línea te informa: Cambio de Contraseña",
  html: `<p>Estimado (a): CLIENTE EJEMPLO</p>
<p>Te notificamos que tu Cambio de Contraseña fue relizado exitosamente. A continuación, te compartimos el detalle de la misma:</p>
<p>Fecha y hora: 20/12/2026 20:05:38</p>
<p>Recuerda que Banpaís nunca solicitará tus datos personales ni contraseñas por mensajes de texto, WhatsApp o llamadas.</p>`,
};

export const GMAIL_FORWARDING = {
  from: "forwarding-noreply@google.com",
  subject: "Confirmación de reenvío de Gmail: recibir correo de cliente@example.com",
  html: `<p>cliente@example.com ha solicitado reenviar automáticamente el correo a tu dirección ordo.aapp+alias@gmail.com.</p>
<p>Para permitir que cliente@example.com reenvíe automáticamente el correo a tu dirección, haz clic en el enlace que aparece más abajo para confirmar la solicitud.</p>`,
};

// Real "Notificación Movimiento Monetario" layout (personal data changed).
export const BAC_ACCOUNT_MOVEMENT = {
  from: "BAC Honduras <alerta@baccredomatic.com>",
  subject: "Notificación Movimiento Monetario",
  html: `<table><tr><td><h3>Hola CLIENTE EJEMPLO ,</h3></td></tr>
<tr><td>Se ha realizado una transacción por</td><td>LPS 150.00</td></tr></table>
<p>Estimado(a) CLIENTE EJEMPLO</p>
<p>BAC Credomatic le informa que se ha realizado una transacción en su cuenta en LPS, número *****1111, por un monto de 150.00 LPS.</p>
<table><tr><td>Fecha</td><td>21/12/2026 a las 8:11:27</td></tr>
<tr><td>Monto enviado</td><td>150.00 LPS.</td></tr></table>
<p>Por favor verifique su transacción en el histórico transaccional de nuestra Banca en Línea.</p>`,
};
