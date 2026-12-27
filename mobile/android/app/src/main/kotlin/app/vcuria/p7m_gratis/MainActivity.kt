package app.vcuria.p7m_gratis

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private val reader = Executors.newSingleThreadExecutor()
    private var pickResult: MethodChannel.Result? = null
    private val pickRequest = 1942
    private val pickMimeTypes = arrayOf(
        "application/pkcs7-mime",
        "application/x-pkcs7-mime",
        "application/pkcs7-signature",
        "application/x-pkcs7-signature",
        "application/pdf",
        "text/xml",
        "application/xml",
        "application/octet-stream",
    )
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.vcuria.p7m/files")
        channel!!.setMethodCallHandler { call, result ->
            if (call.method == "verifyTrust") {
                val leaf = call.argument<ByteArray>("leaf")
                val certificates = call.argument<List<ByteArray>>("certificates") ?: emptyList()
                val time = call.argument<Number>("time")?.toLong() ?: System.currentTimeMillis()
                if (leaf == null || certificates.size > 100) result.error("CERT", "Certificati non validi", null)
                else reader.execute {
                    val answer = CertificateTrust.verify(leaf, certificates, time)
                    runOnUiThread { result.success(answer) }
                }
            } else if (call.method == "initialFile") {
                val uri = documentUri(intent)
                // Riaperta dalle app recenti: il permesso sul file di allora può essere
                // scaduto. Si parte dalla schermata iniziale, senza mostrare un errore.
                val fromHistory = (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0
                if (uri == null) result.success(null) else read(uri) { data, error ->
                    if (error == null) result.success(data)
                    else if (fromHistory) result.success(null)
                    else result.error("READ", error, null)
                }
            } else if (call.method == "pickFile") {
                if (pickResult != null) {
                    result.error("BUSY", "Selezione già in corso", null)
                    return@setMethodCallHandler
                }
                pickResult = result
                val picker = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "*/*"
                    putExtra(Intent.EXTRA_MIME_TYPES, pickMimeTypes)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                startActivityForResult(picker, pickRequest)
            } else result.notImplemented()
        }
    }
    private fun documentUri(source: Intent?): Uri? = when(source?.action) {
        Intent.ACTION_VIEW -> source.data
        Intent.ACTION_SEND -> source.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
        else -> null
    }
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        documentUri(intent)?.let { uri -> read(uri) { data, error ->
            channel?.invokeMethod(if (error == null) "openFile" else "fileError", data ?: error)
        } }
    }
    private fun read(uri: Uri, complete: (Map<String, Any>?, String?) -> Unit) {
        reader.execute {
            try {
                require(uri.scheme == "content" || uri.scheme == "file")
                var name = uri.lastPathSegment?.substringAfterLast('/')?.takeIf { it.isNotBlank() } ?: "documento.p7m"
                if (uri.scheme == "content") {
                    contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                        if (cursor.moveToFirst()) name = cursor.getString(0)?.takeIf { it.isNotBlank() } ?: name
                    }
                }
                val bytes = contentResolver.openInputStream(uri)!!.use { stream ->
                    val output = java.io.ByteArrayOutputStream()
                    val buffer = ByteArray(65536)
                    while (true) {
                        val count = stream.read(buffer)
                        if (count < 0) break
                        require(output.size() + count <= 50 * 1024 * 1024) { "Limite di 50 MB superato" }
                        output.write(buffer, 0, count)
                    }
                    output.toByteArray()
                }
                runOnUiThread { complete(mapOf("bytes" to bytes, "name" to name), null) }
            } catch (e: Exception) {
                // I messaggi del sistema sono tecnici e in inglese: si mostra solo il nostro.
                val message = e.message?.takeIf { it.startsWith("Limite di 50 MB") }
                    ?: "Impossibile leggere il documento: non è più disponibile. Riaprilo dall’app da cui arriva."
                runOnUiThread { complete(null, message) }
            }
        }
    }
    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != pickRequest) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val pending = pickResult
        pickResult = null
        if (pending == null) return
        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            pending.success(null)
            return
        }
        read(data.data!!) { map, error ->
            if (error != null) pending.error("READ", error, null) else pending.success(map)
        }
    }
    override fun onDestroy() { reader.shutdown(); super.onDestroy() }
}
