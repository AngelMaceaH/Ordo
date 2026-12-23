# Política de privacidad de Ordo

Última actualización: 23 de diciembre de 2026

Ordo es una aplicación personal para organizar finanzas, metas y hábitos. Esta política explica qué datos usa y cómo.

## Qué datos usa Ordo

- **Correos reenviados a la bandeja de Ordo.** Ordo accede en modo de **solo lectura** (permiso `gmail.readonly`) a la bandeja dedicada `ordo.aapp@gmail.com`. Solo procesa los correos que cada usuario reenvía a su dirección de captura, para registrar los movimientos bancarios que describen: monto, comercio, fecha y los últimos 4 dígitos de la tarjeta o cuenta.
- **Notificaciones de las apps de banco que el usuario elige (solo Android).** Si el usuario da acceso a las notificaciones, Android le entrega a Ordo todas las del teléfono; Ordo descarta por el nombre de la app las que no son de las apps elegidas, sin leer su contenido, guardarlas ni enviarlas. De las elegidas envía el título y el texto para registrar el movimiento, también con Ordo cerrado. Las que contienen códigos de verificación, claves o contraseñas también se descartan en el teléfono.
- **Datos de la cuenta de Ordo:** nombre, correo, moneda y los movimientos que el usuario registra o confirma.
- **Avisos para dormir (solo Android, si el usuario los activa).** De noche, Ordo revisa si la pantalla está encendida para insistir en que duerma. No mira qué app está abierta, y ni eso ni las horas elegidas salen del teléfono.
- **Avisos de pagos (solo Android, si el usuario los activa).** Ordo guarda en el teléfono qué se paga y qué día para avisar con la app cerrada. El aviso dice el nombre del pago, nunca el monto, y no sale del teléfono.
- **Recordatorios de tomar agua (si el usuario los activa en ese dispositivo).** El horario elegido se queda en el dispositivo. El aviso muestra cuánta agua lleva el usuario ese día.
- **Cálculo del sueño (solo Android, si el usuario da el acceso).** Con el permiso de datos de uso, Ordo mira cuándo se encendió, apagó, bloqueó y desbloqueó la pantalla en los últimos días para calcular cuánto durmió el usuario. Android incluye en esa lista las apps abiertas; Ordo las descarta sin leerlas ni guardarlas. Las horas de uso no salen del teléfono: solo se guardan los minutos dormidos, como si el usuario los anotara.
- **Hábitos, peso y recompensas:** los hábitos que el usuario crea y los días que marca, su rutina de ejercicio (objetivo, días, duración, lugar y nivel), los pesos que registra, su peso meta, cuánto durmió y cómo se sintió cada día, y las recompensas que define y canjea. El peso, el sueño y el ánimo son datos de salud: solo se usan para mostrarle al usuario su propio progreso.
- **Metas de vida:** las metas que el usuario escribe, por qué le importan, sus pasos y sus fechas. No se envían al Chat.

Ordo no lee el correo personal de ningún usuario. Solo lee lo que el usuario decide reenviar a la bandeja de Ordo.

## Cómo se usan

Los datos se usan únicamente para mostrarle al usuario sus propios movimientos, resúmenes y progreso dentro de la app. Cada usuario solo puede ver sus propios datos.

Si un correo o una notificación no se puede interpretar con reglas, su texto puede enviarse a un proveedor de inteligencia artificial (Anthropic) solo para extraer el movimiento. Ese proveedor no usa los datos para entrenar modelos.

Cuando el usuario escribe en el Chat, Ordo calcula las cifras en el dispositivo y envía a otro proveedor de inteligencia artificial (Cloudflare Workers AI) la pregunta, las últimas de esa conversación y un resumen: totales de cuentas, ahorros y deudas; ingresos y gastos de este mes y del anterior, por categoría; próximos pagos; presupuestos; metas; y una proyección de los próximos meses. No envía el nombre del usuario, su correo, números de cuenta ni los comercios donde compró. También envía sus hábitos (nombre, días marcados por semana y rachas), su rutina de ejercicio (días, duración, lugar y los ejercicios que tocan, no su objetivo), su nivel, su XP y sus recompensas. No envía su peso, su sueño ni su ánimo. Ese proveedor no usa los datos para entrenar modelos. Ordo no guarda las preguntas ni las respuestas, solo cuántas se hicieron en el día.

## Lo que Ordo no hace

- No vende, comparte ni alquila datos a terceros.
- No usa los datos para publicidad.
- No modifica, envía ni borra correos.

## Conservación y eliminación

Los datos se guardan mientras el usuario tenga su cuenta. El usuario puede pedir que se eliminen su cuenta y todos sus datos escribiendo a `ordo.aapp@gmail.com`.

## Contacto

`ordo.aapp@gmail.com`
