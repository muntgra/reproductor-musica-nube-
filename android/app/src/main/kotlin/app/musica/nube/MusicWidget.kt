package app.musica.nube

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.os.Handler
import android.os.HandlerThread
import android.view.KeyEvent
import android.widget.RemoteViews

/**
 * WIDGETS "Música" de la pantalla de inicio — 4 variantes (cada una aparece
 * por separado en el selector de widgets del celular):
 *
 *   MusicWidget        Barra    (4×1)  carátula, canción, anterior/pausa/siguiente
 *   MusicWidgetCard    Tarjeta  (4×2)  carátula grande, estado, canción y controles grandes
 *   MusicWidgetCover   Carátula (2×2)  la carátula ocupa todo, texto y pausa encima
 *   MusicWidgetMini    Mini     (2×1)  carátula + pausa + siguiente
 *
 * DATOS: la parte Flutter (android_extras.dart) manda por el canal
 * "musica/widget" la canción, la carátula, si suena y los colores del tema y
 * del acento de la app. Se guardan en preferencias propias, así los widgets se
 * redibujan aunque la app esté cerrada.
 *
 * RENDIMIENTO (prioridad):
 *  - Todo se arma en un hilo aparte (nunca en el de la app: antes, abrir la
 *    imagen trababa la interfaz al cambiar de canción).
 *  - La carátula se abre y achica UNA vez por canción y se guarda en memoria.
 *  - Si sólo cambió "suena / en pausa", se manda únicamente el ícono
 *    (partiallyUpdateAppWidget), sin volver a enviar imágenes.
 *  - Si no cambió nada, no se manda nada.
 *
 * BOTONES: envían teclas multimedia (como unos auriculares) al receptor de
 * audio_service, que las pasa al reproductor. Tocar el resto abre la app.
 */
open class MusicWidget : AppWidgetProvider() {
    open val kind: Kind get() = Kind.BAR

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        Renderer.post { Renderer.renderFull(context.applicationContext, kind, ids) }
    }

    enum class Kind(val layout: Int, val artPx: Int, val artRound: Float) {
        BAR(R.layout.widget_player, 168, 0.22f),
        CARD(R.layout.widget_card, 360, 0.16f),
        COVER(R.layout.widget_cover, 520, 0f),
        MINI(R.layout.widget_mini, 144, 0.24f),
    }

    companion object {
        const val PREFS = "musica_widget"

        /** Proveedor de cada variante (para buscar sus widgets en la pantalla). */
        private val providers = mapOf(
            Kind.BAR to MusicWidget::class.java,
            Kind.CARD to MusicWidgetCard::class.java,
            Kind.COVER to MusicWidgetCover::class.java,
            Kind.MINI to MusicWidgetMini::class.java,
        )

        fun save(context: Context, d: Map<String, Any?>) {
            val e = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            for ((k, v) in d) {
                when (v) {
                    is String -> e.putString(k, v)
                    is Boolean -> e.putBoolean(k, v)
                    is Int -> e.putLong(k, v.toLong())
                    is Long -> e.putLong(k, v)
                }
            }
            e.apply()
        }

        /** Llamado desde MainActivity con datos nuevos. */
        fun updateAll(context: Context) {
            val app = context.applicationContext
            Renderer.post { Renderer.refresh(app) }
        }

        fun idsOf(context: Context, kind: Kind): IntArray {
            val m = AppWidgetManager.getInstance(context)
            return m.getAppWidgetIds(ComponentName(context, providers.getValue(kind)))
        }
    }

    /** Todo el dibujo pasa por acá, en un único hilo de fondo. */
    object Renderer {
        private val thread = HandlerThread("musica-widget").apply { start() }
        private val handler = Handler(thread.looper)

        fun post(job: () -> Unit) {
            handler.post {
                try {
                    job()
                } catch (_: Throwable) {
                    // Un widget nunca debe tirar abajo la app.
                }
            }
        }

        // Último estado enviado (para mandar sólo lo que cambió).
        private var lastKey: String? = null
        private var lastPlaying: Boolean? = null

        // Carátulas ya preparadas para la canción actual (una por tamaño).
        private var artPath = ""
        private val artCache = HashMap<Kind, Bitmap?>()

        fun refresh(context: Context) {
            val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val playing = p.getBoolean("playing", false)
            // Todo menos "suena/pausa": si nada de esto cambió, alcanza con el ícono.
            val key = listOf("title", "artist", "art").joinToString("\u0001") { p.getString(it, "") ?: "" } +
                listOf("bg", "text", "muted", "icon", "accent", "onAccent").joinToString(",") { p.getLong(it, 0).toString() }
            if (key == lastKey) {
                if (playing != lastPlaying) {
                    lastPlaying = playing
                    for (k in Kind.values()) {
                        val ids = idsOf(context, k)
                        if (ids.isEmpty()) continue
                        val v = RemoteViews(context.packageName, k.layout)
                        v.setImageViewResource(R.id.w_play, if (playing) R.drawable.ic_w_pause else R.drawable.ic_w_play)
                        stateText(v, k, playing, p.getLong("accent", 0xFF3B82F6).toInt())
                        AppWidgetManager.getInstance(context).partiallyUpdateAppWidget(ids, v)
                    }
                }
                return
            }
            lastKey = key
            lastPlaying = playing
            for (k in Kind.values()) {
                val ids = idsOf(context, k)
                if (ids.isNotEmpty()) renderFull(context, k, ids)
            }
        }

        fun renderFull(context: Context, k: Kind, ids: IntArray) {
            if (ids.isEmpty()) return
            val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            fun color(key: String, def: Long) = p.getLong(key, def).toInt()
            val bg = color("bg", 0xFF18181B)
            val text = color("text", 0xFFFFFFFF)
            val muted = color("muted", 0xFFA1A1AA)
            val icon = color("icon", 0xFFEDEDED)
            val accent = color("accent", 0xFF3B82F6)
            val onAccent = color("onAccent", 0xFFFFFFFF)
            val playing = p.getBoolean("playing", false)
            val title = p.getString("title", "Música JB Nube") ?: "Música JB Nube"
            val artist = p.getString("artist", "Tocá para elegir música") ?: ""
            val art = artFor(p.getString("art", "") ?: "", k)

            val v = RemoteViews(context.packageName, k.layout)
            // Fondo (la Carátula no tiene: la imagen es el fondo).
            if (k != Kind.COVER) {
                v.setInt(R.id.w_bg, "setColorFilter", bg)
                // Brillo del color de la app que se funde con el fondo.
                v.setInt(R.id.w_glow, "setColorFilter", accent)
                v.setInt(R.id.w_glow, "setImageAlpha", if (k == Kind.CARD) 70 else 46)
            }
            if (k != Kind.MINI) v.setTextViewText(R.id.w_title, title)
            if (k != Kind.MINI) v.setTextViewText(R.id.w_artist, artist)
            if (k == Kind.COVER) {
                // Sobre la imagen: texto blanco y una sombra degradada abajo.
                v.setTextColor(R.id.w_title, 0xFFFFFFFF.toInt())
                v.setTextColor(R.id.w_artist, 0xD9FFFFFF.toInt())
                v.setInt(R.id.w_next, "setColorFilter", 0xFFFFFFFF.toInt())
            } else {
                if (k != Kind.MINI) v.setTextColor(R.id.w_title, text)
                if (k != Kind.MINI) v.setTextColor(R.id.w_artist, muted)
                v.setInt(R.id.w_next, "setColorFilter", icon)
                if (k != Kind.MINI) v.setInt(R.id.w_prev, "setColorFilter", icon)
            }
            v.setInt(R.id.w_play_bg, "setColorFilter", accent)
            v.setInt(R.id.w_play, "setColorFilter", onAccent)
            v.setImageViewResource(R.id.w_play, if (playing) R.drawable.ic_w_pause else R.drawable.ic_w_play)
            stateText(v, k, playing, accent)

            if (art != null) v.setImageViewBitmap(R.id.w_art, art) else v.setImageViewResource(R.id.w_art, R.mipmap.ic_launcher)

            // Tocar la carátula o el texto abre la app.
            val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
            if (open != null) {
                val pi = PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                v.setOnClickPendingIntent(R.id.w_root, pi)
                v.setOnClickPendingIntent(R.id.w_art, pi)
            }
            val pp = mediaKey(context, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE)
            v.setOnClickPendingIntent(R.id.w_play_box, pp)
            v.setOnClickPendingIntent(R.id.w_play, pp)
            v.setOnClickPendingIntent(R.id.w_next, mediaKey(context, KeyEvent.KEYCODE_MEDIA_NEXT))
            if (k == Kind.BAR || k == Kind.CARD) {
                v.setOnClickPendingIntent(R.id.w_prev, mediaKey(context, KeyEvent.KEYCODE_MEDIA_PREVIOUS))
            }
            AppWidgetManager.getInstance(context).updateAppWidget(ids, v)
        }

        /** Tarjeta: "SONANDO" / "EN PAUSA" en el color de la app. */
        private fun stateText(v: RemoteViews, k: Kind, playing: Boolean, accent: Int) {
            if (k != Kind.CARD) return
            v.setTextViewText(R.id.w_state, if (playing) "SONANDO" else "EN PAUSA")
            v.setTextColor(R.id.w_state, accent)
        }

        /** Carátula lista para la variante [k] (se prepara una vez por canción). */
        private fun artFor(path: String, k: Kind): Bitmap? {
            if (path != artPath) {
                artPath = path
                artCache.clear()
            }
            if (path.isEmpty()) return null
            return artCache.getOrPut(k) { loadArt(path, k.artPx, k.artRound) }
        }

        /** Abre la imagen ya achicada (nunca a tamaño completo) y redondea las esquinas. */
        private fun loadArt(path: String, px: Int, round: Float): Bitmap? = try {
            val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(path, o)
            var s = 1
            while (o.outWidth / (s * 2) >= px && o.outHeight / (s * 2) >= px) s *= 2
            val src = BitmapFactory.decodeFile(path, BitmapFactory.Options().apply { inSampleSize = s })
            if (src == null) null else {
                // Recorte cuadrado al centro, al tamaño justo.
                val side = minOf(src.width, src.height)
                val size = minOf(side, px)
                val out = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
                val c = Canvas(out)
                val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
                val dst = RectF(0f, 0f, size.toFloat(), size.toFloat())
                if (round > 0f) {
                    c.drawRoundRect(dst, size * round, size * round, paint)
                    paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
                }
                val sx = (src.width - side) / 2
                val sy = (src.height - side) / 2
                c.drawBitmap(src, android.graphics.Rect(sx, sy, sx + side, sy + side), dst, paint)
                if (src != out) src.recycle()
                out
            }
        } catch (_: Throwable) {
            null
        }

        /** Tecla multimedia dirigida al receptor de audio_service. */
        private fun mediaKey(context: Context, code: Int): PendingIntent {
            val i = Intent(Intent.ACTION_MEDIA_BUTTON)
                .setComponent(ComponentName(context, "com.ryanheise.audioservice.MediaButtonReceiver"))
                .putExtra(Intent.EXTRA_KEY_EVENT, KeyEvent(KeyEvent.ACTION_DOWN, code))
            return PendingIntent.getBroadcast(context, code, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }
    }
}

/** Tarjeta (4×2). */
class MusicWidgetCard : MusicWidget() {
    override val kind: Kind get() = Kind.CARD
}

/** Carátula (2×2). */
class MusicWidgetCover : MusicWidget() {
    override val kind: Kind get() = Kind.COVER
}

/** Mini (2×1). */
class MusicWidgetMini : MusicWidget() {
    override val kind: Kind get() = Kind.MINI
}
