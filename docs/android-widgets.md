# Widgets de Android

Cinco widgets nativos para la pantalla de inicio, sin dependencias nuevas. Se agregan desde Configuración > Widgets o manteniendo presionada la pantalla de inicio.

| Widget | Muestra | Botón |
| --- | --- | --- |
| Puedes gastar | Lo que queda en la tarjeta, repartido entre los días hasta el salario: la misma cuenta que Inicio | `+ Gasto`: abre Ordo, pide la huella y muestra el formulario de gasto |
| Agua | Los vasos de hoy y la meta | Marca un vaso sin abrir Ordo |
| Racha | Los días seguidos, si hoy ya cuenta y el XP que falta para el siguiente nivel | Ninguno; al tocarlo abre Nivel |
| Sueño | Las horas de anoche y, con los avisos para dormir encendidos, a qué hora acostarse hoy | `Anotar`, solo si falta la noche: abre Sueño |
| Peso | El último peso, de qué día es y la meta | `+ Peso`: abre Ordo, pide la huella y muestra el formulario de peso |

## Cómo se actualizan

- La app les dice los datos al abrirse y con cada cambio (`home_widget_providers.dart`, `water_reminder_card.dart`). Con Ordo cerrado muestran lo último que supieron; el de gasto dice de qué día son los datos si no son de hoy.
- A medianoche se dibujan de nuevo: el agua vuelve a cero y el monto se reparte entre un día menos. Desde el día del salario ya no hay monto hasta abrir Ordo.
- La racha sale del último día con XP que dice el servidor (`last_activity_date`): si fue ayer, pide seguirla hoy. Si ya pasó más tiempo y Ordo no se ha abierto, pide abrirlo en vez de mostrar un número que quizás ya no es.
- El día del widget de sueño empieza a las 4 a. m.: quien sigue despierto a la una aún ve la noche anterior.
- Un vaso marcado en el widget espera en el teléfono, igual que los del recordatorio, y Ordo lo anota al abrirse.

## Privacidad

La pantalla de inicio la ve cualquiera y el bloqueo de Ordo no la cubre. Por eso el monto sale oculto: el ojo lo muestra 15 segundos. Configuración > Widgets tiene "Mostrar siempre lo que puedes gastar"; si los montos están ocultos en la app, el widget también los oculta. Al cerrar sesión se borra lo de los cinco. La racha, el sueño y el peso se ven siempre: quien no quiera mostrar su peso no agrega ese widget.

## Dónde está

`SpendWidget.kt`, `WaterWidget.kt`, `StreakWidget.kt`, `SleepWidget.kt`, `WeightWidget.kt`, `HomeWidget.kt` y `WidgetChannelHandler.kt`; en Dart, `app/lib/features/home_widgets/`. Los colores de `res/values*/widget_colors.xml` son los de los módulos en `theme.dart`: si cambian allá, cámbialos aquí.
