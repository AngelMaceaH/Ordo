package com.ordo.ordo

/** What the notices say. They show on the lock screen: nothing private. */
object BedtimeMessages {
    private val screens = listOf(
        "Tus ojos pidieron vacaciones" to "Hora de apagar las pantallas. El celular también necesita descansar de ti.",
        "La pantalla ya hizo su turno" to "Apágala y dale a tu cerebro la señal de que se acabó el día.",
        "Modo murciélago activado" to "Menos luz, más calma. Deja las pantallas por hoy.",
        "Internet seguirá ahí mañana" to "Lo revisamos y no se va a ningún lado. Apaga las pantallas.",
        "Última llamada para las pantallas" to "Un libro, una ducha o mirar al techo: todo vale menos el celular.",
        "Tu melatonina está tocando la puerta" to "La luz de la pantalla no la deja entrar. Apágala un rato.",
        "Se cierra el telón" to "Fin de la función de hoy. Guarda las pantallas y baja las luces.",
    )

    private val bed = listOf(
        "Tu almohada preguntó por ti" to "Ya es hora de dormir. No la hagas esperar.",
        "Próxima parada: tu cama" to "Hora de dormir. Favor de bajar con todas sus pertenencias.",
        "Tu yo de mañana te lo agradece" to "Acuéstate ya y levántate como nuevo.",
        "La luna ya marcó su entrada" to "Ahora te toca a ti marcar la salida. A dormir.",
        "Hora de cargar batería" to "La tuya, no la del celular. A dormir.",
        "Reunión urgente con tu cama" to "Empieza ahora, dura toda la noche y no hay que hablar.",
        "Las ovejas ya hicieron fila" to "Solo faltas tú para empezar a contarlas.",
    )

    /** Each group is more serious than the one before. */
    private val insist = listOf(
        listOf(
            "Te estoy viendo" to "Bueno, veo la pantalla encendida. Quedamos en que ibas a dormir.",
            "¿Un videíto más?" to "Así empezó también el anterior. A la cama.",
            "Las ovejas se están aburriendo" to "Van por la 48 y tú sigues en el celular.",
        ),
        listOf(
            "Segundo aviso, y ya no sonrío" to "Suelta el celular. Nada de lo que ves ahí es más importante que dormir.",
            "La alarma no se va a mover" to "Cada minuto aquí es un minuto menos de sueño.",
            "Tu cama puso una queja formal" to "Dice que la dejaste plantada. Ve a arreglarlo.",
        ),
        listOf(
            "Esto ya es personal" to "Celular boca abajo, luces apagadas y ojos cerrados. Ahora.",
            "Negociación terminada" to "No hay cinco minutitos más. A dormir.",
            "Mañana vas a parecer zombi" to "Y no de los que corren. Apaga la pantalla.",
        ),
        listOf(
            "¡A DORMIR YA!" to "Bloquea el teléfono. No lo voy a dejar de repetir.",
            "¡SUELTA ESE CELULAR!" to "Voy a volver en 5 minutos, y en otros 5, y en otros 5.",
            "¡APAGA LA PANTALLA!" to "Ganas tú si te duermes. Si no, gano yo con otro aviso.",
        ),
    )

    /** A title and its text. [turn] changes which one is told, every night. */
    fun of(notice: BedtimeNotice, turn: Int): Pair<String, String> {
        val options = when (notice.stage) {
            BedtimeStage.SCREENS -> screens
            BedtimeStage.BED -> bed
            BedtimeStage.INSIST -> insist[(notice.level - 1).coerceIn(insist.indices)]
        }
        return options[Math.floorMod(turn, options.size)]
    }
}
