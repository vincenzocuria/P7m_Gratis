package app.vcuria.p7m_gratis

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import android.widget.Toast
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private val reader = Executors.newSingleThreadExecutor()
    private var pickResult: MethodChannel.Result? = null
    private val pickRequest = 1942
    private var saveResult: MethodChannel.Result? = null
    private var saveBytes: ByteArray? = null
    private var saveName = ""
    private val saveRequest = 1943
    // Ultimo documento aperto: Android può chiudere l'app in secondo piano e poi
    // ricrearla con l'intent del primo avvio, che può essere di un altro file.
    private var lastUri: Uri? = null
    private var restored = false
    private val lastUriKey = "p7m.lastUri"
    private val pickMimeTypes = arrayOf(
        "application/pkcs7-mime",
        "application/x-pkcs7-mime",
        "application/pkcs7-signature",
        "application/x-pkcs7-signature",
        "application/pdf",
        "text/xml",
        "application/xml",
        "application/octet-stream",
        // Email e PEC non si leggono qui, ma chi le sceglie trova indicata ApriPEC.
        "message/rfc822",
        "application/vnd.ms-outlook",
    )
    override fun onCreate(savedInstanceState: Bundle?) {
        restored = savedInstanceState != null
        lastUri = if (savedInstanceState == null) documentUri(intent)
            else savedInstanceState.getString(lastUriKey)?.let(Uri::parse)
        super.onCreate(savedInstanceState)
    }
    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        lastUri?.let { outState.putString(lastUriKey, it.toString()) }
    }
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
                val uri = lastUri
                // Riaperta dalle app recenti o ricreata da Android: il permesso sul file di allora può essere
                // scaduto. Si parte dalla schermata iniziale, senza mostrare un errore.
                val fromHistory = restored || (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0
                if (uri == null) result.success(null) else read(uri) { data, error ->
                    if (error == null) result.success(data)
                    else if (fromHistory) result.success(null)
                    else result.error("READ", error, null)
                }
            } else if (call.method == "forgetFile") {
                lastUri = null
                result.success(null)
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
                try {
                    startActivityForResult(picker, pickRequest)
                } catch (e: ActivityNotFoundException) {
                    pickResult = null
                    result.error("READ", "Impossibile leggere i documenti: manca l’app File del dispositivo.", null)
                }
            } else if (call.method == "saveFile") {
                val bytes = call.argument<ByteArray>("bytes")
                val name = call.argument<String>("name")
                if (bytes == null || name.isNullOrBlank()) {
                    result.error("SAVE", "Dati da salvare mancanti", null)
                    return@setMethodCallHandler
                }
                if (saveResult != null) {
                    result.error("BUSY", "Salvataggio già in corso", null)
                    return@setMethodCallHandler
                }
                saveResult = result
                saveBytes = bytes
                saveName = name
                val extension = name.substringAfterLast('.', "").lowercase()
                val creator = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension)
                        ?: "application/octet-stream"
                    putExtra(Intent.EXTRA_TITLE, name)
                }
                try {
                    startActivityForResult(creator, saveRequest)
                } catch (e: ActivityNotFoundException) {
                    saveResult = null
                    saveBytes = null
                    result.error("SAVE", "Manca l’app File del dispositivo", null)
                }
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
        documentUri(intent)?.let { uri -> lastUri = uri; read(uri) { data, error ->
            channel?.invokeMethod(if (error == null) "openFile" else "fileError", data ?: error)
        } }
    }
    private fun read(uri: Uri, complete: (Map<String, Any>?, String?) -> Unit) {
        reader.execute {
            try {
                require(uri.scheme == "content" || uri.scheme == "file")
                var name = uri.lastPathSegment?.substringAfterLast('/')?.takeIf { it.isNotBlank() } ?: "documento.p7m"
                if (uri.scheme == "content") {
                    name = displayName(uri) ?: name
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
    private fun displayName(uri: Uri): String? =
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) cursor.getString(0)?.takeIf { it.isNotBlank() } else null
        }
    /** Scrive la copia nel punto scelto e restituisce il nome con cui è stata salvata. */
    private fun write(uri: Uri, bytes: ByteArray, name: String, result: MethodChannel.Result) {
        reader.execute {
            try {
                // "wt" svuota il file prima di scrivere: con "w", da Android 10, sostituendo
                // un file più lungo resterebbe in fondo un pezzo di quello vecchio.
                val stream = try {
                    contentResolver.openOutputStream(uri, "wt")
                } catch (e: Exception) {
                    contentResolver.openOutputStream(uri, "w")
                }
                requireNotNull(stream).use { it.write(bytes) }
                val saved = keepExtension(uri, name)
                runOnUiThread { result.success(saved) }
            } catch (e: Exception) {
                runOnUiThread { result.error("SAVE", "Salvataggio non riuscito", null) }
            }
        }
    }
    /**
     * Android ha chiuso l'app mentre si sceglieva dove salvare: i dati non ci sono
     * più, ma il file è già stato creato, vuoto. Si toglie e si avvisa. Un file con
     * del contenuto, o di lunghezza sconosciuta, non si tocca mai.
     */
    private fun discardEmpty(uri: Uri) {
        reader.execute {
            try {
                val size = contentResolver.openFileDescriptor(uri, "r")?.use { it.statSize }
                if (size == 0L) DocumentsContract.deleteDocument(contentResolver, uri)
            } catch (e: Exception) {
                // Il gestore dei file non permette di eliminarlo: resta l'avviso.
            }
            runOnUiThread {
                Toast.makeText(applicationContext, "Salvataggio non riuscito. Riprova.", Toast.LENGTH_LONG).show()
            }
        }
    }
    /** Rimette l'estensione se il nome scelto non l'ha più, o se finisce come "a.p7m (1)". */
    private fun keepExtension(uri: Uri, wanted: String): String = try {
        val current = displayName(uri) ?: wanted
        val extension = wanted.substringAfterLast('.', "")
        if (extension.isEmpty() || current.endsWith(".$extension", ignoreCase = true)) current
        else {
            val copy = Regex("^(.*)\\.${Regex.escape(extension)}( \\(\\d+\\))$", RegexOption.IGNORE_CASE).find(current)
            val target = if (copy == null) "$current.$extension"
                else "${copy.groupValues[1]}${copy.groupValues[2]}.$extension"
            DocumentsContract.renameDocument(contentResolver, uri, target)?.let { displayName(it) } ?: current
        }
    } catch (e: Exception) {
        // Il file è già salvato: il nome resta quello dato dal telefono.
        wanted
    }
    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == saveRequest) {
            val pending = saveResult
            val bytes = saveBytes
            saveResult = null
            saveBytes = null
            val target = data?.data
            if (resultCode != Activity.RESULT_OK || target == null) pending?.success(null)
            else if (bytes == null || pending == null) discardEmpty(target)
            else write(target, bytes, saveName, pending)
            return
        }
        if (requestCode != pickRequest) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val pending = pickResult
        pickResult = null
        if (pending == null) {
            // App ricreata durante la scelta: il file scelto si apre all'avvio.
            if (resultCode == Activity.RESULT_OK) data?.data?.let { lastUri = it; restored = false }
            return
        }
        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            pending.success(null)
            return
        }
        val uri = data.data!!
        read(uri) { map, error ->
            if (error != null) pending.error("READ", error, null) else {
                lastUri = uri
                pending.success(map)
            }
        }
    }
    override fun onDestroy() { reader.shutdown(); super.onDestroy() }
}
