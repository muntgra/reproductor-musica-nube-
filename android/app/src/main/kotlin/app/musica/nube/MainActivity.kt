package app.musica.nube

import android.app.Activity
import android.app.NotificationManager
import android.app.RecoverableSecurityException
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.ryanheise.audioservice.AudioServiceActivity
import java.io.File

// AudioServiceActivity (de audio_service) en lugar de FlutterActivity: comparte el
// motor de Flutter con el servicio de audio, así la música sigue sonando cuando la
// pantalla se apaga o se cierra la app desde "recientes".
class MainActivity : AudioServiceActivity() {
    /// Respuesta pendiente de "borrar canción" mientras el sistema le pregunta
    /// al usuario si permite borrar el archivo.
    private var pendingDelete: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Canal por el que la parte Flutter (android_extras.dart) le pasa al
        // widget de la pantalla de inicio la canción y los colores actuales.
        // Se registra en el motor compartido, así sigue funcionando aunque la
        // pantalla de la app se cierre mientras suena música.
        val app = applicationContext
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "musica/widget").setMethodCallHandler { call, result ->
            if (call.method == "update") {
                @Suppress("UNCHECKED_CAST")
                MusicWidget.save(app, call.arguments as Map<String, Any?>)
                MusicWidget.updateAll(app)
                @Suppress("UNCHECKED_CAST")
                AvisoLauncher.enviar(app, call.arguments as Map<String, Any?>)
                result.success(true)
            } else {
                result.notImplemented()
            }
        }

        // Canal "musica/media" (lo usa system_extras.dart):
        //  · delete(path): borra un audio del teléfono. Primero lo intenta
        //    directo (con "acceso a todos los archivos" alcanza); si Android no
        //    lo deja, le pide permiso al usuario con la ventana del sistema
        //    ("¿Permitir que Música borre este audio?") y espera su respuesta.
        //  · notificationsEnabled / openNotificationSettings: estado de las
        //    notificaciones de la app y acceso directo a su pantalla de ajustes.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "musica/media").setMethodCallHandler { call, result ->
            when (call.method) {
                "delete" -> deleteAudio(call.argument<String>("path") ?: "", result)
                "deleteMany" -> deleteMany(call.argument<List<String>>("paths") ?: emptyList(), result)
                "notificationsEnabled" -> {
                    val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    result.success(if (Build.VERSION.SDK_INT >= 24) nm.areNotificationsEnabled() else true)
                }
                "openNotificationSettings" -> {
                    val i = if (Build.VERSION.SDK_INT >= 26) {
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    } else {
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                    }
                    try {
                        startActivity(i)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun deleteAudio(path: String, result: MethodChannel.Result) {
        val file = File(path)
        // 1) Directo: funciona con acceso total o en Android viejo.
        try {
            if (file.exists() && file.delete()) {
                forgetInMediaStore(path)
                result.success(true)
                return
            }
        } catch (ignored: Exception) {
        }
        if (!file.exists()) {
            result.success(true)
            return
        }
        // 2) Por la biblioteca de medios de Android (pide confirmación al usuario).
        val uri = mediaUri(path)
        if (uri == null) {
            result.success(false)
            return
        }
        try {
            if (Build.VERSION.SDK_INT >= 30) {
                val pi = MediaStore.createDeleteRequest(contentResolver, listOf(uri))
                pendingDelete?.success(false)
                pendingDelete = result
                startIntentSenderForResult(pi.intentSender, REQ_DELETE, null, 0, 0, 0)
                return
            }
            val n = contentResolver.delete(uri, null, null)
            result.success(n > 0 || !file.exists())
        } catch (e: Exception) {
            // Android 10: el sistema pide permiso con una excepción "recuperable".
            if (Build.VERSION.SDK_INT >= 29 && e is RecoverableSecurityException) {
                pendingDelete?.success(false)
                pendingDelete = result
                pendingDeleteUri = uri
                try {
                    startIntentSenderForResult(e.userAction.actionIntent.intentSender, REQ_DELETE_Q, null, 0, 0, 0)
                } catch (ignored: Exception) {
                    pendingDelete = null
                    result.success(false)
                }
            } else {
                result.success(false)
            }
        }
    }

    private var pendingDeleteUri: Uri? = null

    /// Borra VARIOS audios (p. ej. "Borrar todos" en la lista Audios): los que
    /// se pueden se borran directo; para el resto, Android muestra UNA sola
    /// ventana de confirmación con todos juntos (no una por archivo).
    /// Devuelve true; quien llama revisa qué archivos ya no existen.
    private fun deleteMany(paths: List<String>, result: MethodChannel.Result) {
        val rest = ArrayList<Uri>()
        for (p in paths) {
            val f = File(p)
            try {
                if (f.exists() && f.delete()) {
                    forgetInMediaStore(p)
                    continue
                }
            } catch (ignored: Exception) {
            }
            if (!f.exists()) continue
            mediaUri(p)?.let { rest.add(it) }
        }
        if (rest.isEmpty() || Build.VERSION.SDK_INT < 30) {
            if (Build.VERSION.SDK_INT < 30) {
                for (u in rest) {
                    try {
                        contentResolver.delete(u, null, null)
                    } catch (ignored: Exception) {
                    }
                }
            }
            result.success(true)
            return
        }
        try {
            val pi = MediaStore.createDeleteRequest(contentResolver, rest)
            pendingDelete?.success(false)
            pendingDelete = result
            startIntentSenderForResult(pi.intentSender, REQ_DELETE, null, 0, 0, 0)
        } catch (ignored: Exception) {
            result.success(true)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val r = pendingDelete ?: return
        when (requestCode) {
            REQ_DELETE -> {
                pendingDelete = null
                r.success(resultCode == Activity.RESULT_OK)
            }
            REQ_DELETE_Q -> {
                pendingDelete = null
                // Android 10: con el permiso ya dado, se vuelve a intentar borrar.
                val uri = pendingDeleteUri
                pendingDeleteUri = null
                if (resultCode == Activity.RESULT_OK && uri != null) {
                    try {
                        r.success(contentResolver.delete(uri, null, null) > 0)
                    } catch (ignored: Exception) {
                        r.success(false)
                    }
                } else {
                    r.success(false)
                }
            }
        }
    }

    /// Busca el audio en la biblioteca de medios de Android por su ruta.
    private fun mediaUri(path: String): Uri? {
        val base = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        return try {
            contentResolver.query(base, arrayOf(MediaStore.Audio.Media._ID), "${MediaStore.Audio.Media.DATA}=?", arrayOf(path), null)
                ?.use { c -> if (c.moveToFirst()) ContentUris.withAppendedId(base, c.getLong(0)) else null }
        } catch (ignored: Exception) {
            null
        }
    }

    /// Borrado directo: también se quita de la biblioteca de medios de Android
    /// (si no, otras apps seguirían viendo una canción que ya no existe).
    private fun forgetInMediaStore(path: String) {
        try {
            contentResolver.delete(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, "${MediaStore.Audio.Media.DATA}=?", arrayOf(path))
        } catch (ignored: Exception) {
        }
    }

    companion object {
        private const val REQ_DELETE = 4101
        private const val REQ_DELETE_Q = 4102
    }
}
