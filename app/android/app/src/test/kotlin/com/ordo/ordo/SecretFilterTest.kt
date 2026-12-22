package com.ordo.ordo

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Invented texts: no real bank notification has been seen yet. */
class SecretFilterTest {
    @Test
    fun dropsCodesAndPasswords() {
        for (text in listOf(
            "Tu código de verificación es 123456",
            "Tu código para autorizar la compra de L 500.00 es 834211",
            "482913 es tu código BAC",
            "Clave dinámica: 9921",
            "Tu contraseña fue actualizada",
            "Token: 771239",
            "OTP 5512",
        )) assertTrue(text, SecretFilter.isSecret(text))
    }

    @Test
    fun keepsMovements() {
        for (text in listOf(
            "Compra en FARMACIA por L 99.90 con tarjeta ****4321",
            "Compra aprobada por L 1500 en SUPER. Código de autorización 123456",
            "Transferencia recibida por L 12,000.00",
        )) assertFalse(text, SecretFilter.isSecret(text))
    }
}
