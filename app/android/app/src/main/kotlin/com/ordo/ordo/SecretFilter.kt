package com.ordo.ordo

import java.text.Normalizer

/**
 * Bank apps also notify one-time codes and password changes. Those never leave
 * the notification: they are neither stored nor sent.
 */
object SecretFilter {
    private val ACCENTS = Regex("\\p{Mn}+")
    private val SECRET = Regex(
        listOf(
            "codigo (?:de |para )?(?:verificacion|seguridad|acceso|confirmacion|temporal|unico|ingreso)",
            "clave",
            "contrasena",
            "\\botp\\b",
            "\\btoken\\b",
            "\\bpin\\b",
            // Any other code followed by its digits, but not the approval number of a purchase.
            "\\bcodigo\\b(?! de (?:autorizacion|aprobacion|referencia))[\\s\\S]{0,80}?(?<![\\d.,])\\d{4,8}(?![\\d.,]\\d)",
            "(?<![\\d.,])\\d{4,8}\\b[\\s\\S]{0,20}\\bes (?:tu|su) codigo",
        ).joinToString("|"),
    )

    fun isSecret(text: String): Boolean {
        val folded = Normalizer.normalize(text, Normalizer.Form.NFD).replace(ACCENTS, "").lowercase()
        return SECRET.containsMatchIn(folded)
    }
}
