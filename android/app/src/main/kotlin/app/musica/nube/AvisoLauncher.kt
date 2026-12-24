// «AHORA SUENA» PARA LAUNCHER JB (24/12/2026)
// Launcher JB (la pantalla de inicio de Javier, repo Launcher-JB) muestra en su Panel lo que está
// sonando. Antes lo leía con el «Acceso a notificaciones», pero Play Protect bloquea instalar desde
// un APK las apps que lo piden. Ahora ESTA app le avisa: cada vez que cambia la canción o se pausa
// (los mismos datos que van al widget), le manda un mensaje directo SOLO al paquete del launcher,
// con el título, el artista, el álbum, si suena, la posición y una carátula chiquita.
// Si el launcher no está instalado, no se manda nada. No sale nada del celular.
package app.musica.nube

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import java.io.ByteArrayOutputStream

object AvisoLauncher {
    private const val LAUNCHER = "com.boccanera.launcherjb"
    private const val ACCION = "com.boccanera.launcherjb.AHORA_SUENA"

    fun enviar(c: Context, d: Map<String, Any?>) {
        Thread {
            runCatching {
                c.packageManager.getPackageInfo(LAUNCHER, 0) // (sin launcher, nada)
                val hay = d["hay"] as? Boolean ?: true
                val i = Intent(ACCION).setPackage(LAUNCHER)
                    .putExtra("paquete", c.packageName)
                    .putExtra("hay", hay)
                    .putExtra("titulo", if (hay) d["title"] as? String else null)
                    .putExtra("artista", if (hay) d["artist"] as? String else null)
                    .putExtra("album", d["album"] as? String)
                    .putExtra("sonando", d["playing"] as? Boolean ?: false)
                    .putExtra("pos", (d["pos"] as? Number)?.toLong() ?: 0L)
                    .putExtra("dur", (d["dur"] as? Number)?.toLong() ?: 0L)
                    .putExtra("cuando", System.currentTimeMillis())
                val arte = (d["art"] as? String)?.takeIf { hay && it.isNotEmpty() }?.let { caratula(it) }
                if (arte != null) i.putExtra("arte", arte)
                c.sendBroadcast(i)
            }
        }.start()
    }

    /** La carátula en 160 px y JPEG (unos 10 KB): para la tarjeta del Panel alcanza. */
    private fun caratula(ruta: String): ByteArray? = runCatching {
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(ruta, o)
        var s = 1
        while (o.outWidth / (s * 2) >= 160 && o.outHeight / (s * 2) >= 160) s *= 2
        val b = BitmapFactory.decodeFile(ruta, BitmapFactory.Options().apply { inSampleSize = s }) ?: return null
        val chico = Bitmap.createScaledBitmap(b, 160, (160f * b.height / b.width.coerceAtLeast(1)).toInt().coerceAtLeast(1), true)
        ByteArrayOutputStream().also { chico.compress(Bitmap.CompressFormat.JPEG, 85, it) }.toByteArray()
    }.getOrNull()
}
