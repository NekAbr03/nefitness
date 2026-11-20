package com.nekabr.recomp

import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/**
 * Папка через Storage Access Framework.
 *
 * Пользователь один раз выбирает папку в системном picker (Downloads, Google
 * Drive, SD-карта, Nextcloud). Приложение получает persistable-доступ только
 * к этой папке и не просит MANAGE_EXTERNAL_STORAGE.
 */
class SafBridge(private val activity: ComponentActivity) {
    private var pendingResult: MethodChannel.Result? = null

    private val picker = activity.registerForActivityResult(
        ActivityResultContracts.OpenDocumentTree(),
    ) { uri ->
        val result = pendingResult
        pendingResult = null
        if (uri == null) {
            result?.success(null)
            return@registerForActivityResult
        }
        try {
            activity.contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        } catch (_: SecurityException) {
            // Некоторые провайдеры дают только чтение; запись проверим при
            // первой попытке и вернём понятную ошибку.
        }
        result?.success(
            mapOf<String, Any?>(
                "uri" to uri.toString(),
                "name" to (displayName(uri) ?: "Папка"),
            ),
        )
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "pickFolder" -> pickFolder(result)
                "listFiles" -> result.success(listFiles(call.argument<String>("uri") ?: ""))
                "writeFile" -> {
                    val uri = call.argument<String>("uri") ?: ""
                    val name = call.argument<String>("name") ?: "backup"
                    val bytes = call.argument<ByteArray>("bytes")
                        ?: throw IllegalArgumentException("Нет данных файла")
                    result.success(writeFile(uri, name, bytes))
                }
                "readFile" -> result.success(readFile(call.argument<String>("uri") ?: ""))
                "deleteFile" -> result.success(deleteFile(call.argument<String>("uri") ?: ""))
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("saf_error", error.message ?: error.toString(), null)
        }
    }

    private fun pickFolder(result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("saf_busy", "Выбор папки уже открыт", null)
            return
        }
        pendingResult = result
        picker.launch(null)
    }

    private fun listFiles(uriString: String): List<Map<String, Any?>> {
        val tree = Uri.parse(uriString)
        val resolver = activity.contentResolver
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(
            tree,
            DocumentsContract.getTreeDocumentId(tree),
        )
        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_SIZE,
            DocumentsContract.Document.COLUMN_LAST_MODIFIED,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
        )
        val items = mutableListOf<Map<String, Any?>>()
        resolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
            val idIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
            val nameIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
            val sizeIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_SIZE)
            val modifiedIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_LAST_MODIFIED)
            val mimeIndex = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
            while (cursor.moveToNext()) {
                val documentId = cursor.getString(idIndex) ?: continue
                val name = cursor.getString(nameIndex) ?: continue
                val mime = if (mimeIndex >= 0) cursor.getString(mimeIndex) else null
                if (mime == DocumentsContract.Document.MIME_TYPE_DIR) continue
                if (!name.startsWith("nefitness-backup")) continue
                val documentUri = DocumentsContract.buildDocumentUriUsingTree(tree, documentId)
                items.add(
                    mapOf<String, Any?>(
                        "uri" to documentUri.toString(),
                        "name" to name,
                        "size" to if (sizeIndex >= 0) cursor.getLong(sizeIndex) else 0L,
                        "modified" to if (modifiedIndex >= 0) cursor.getLong(modifiedIndex) else 0L,
                    ),
                )
            }
        }
        return items
    }

    private fun writeFile(uriString: String, name: String, bytes: ByteArray): String {
        val tree = Uri.parse(uriString)
        val resolver = activity.contentResolver
        val documentUri = DocumentsContract.createDocument(
            resolver,
            tree,
            "application/octet-stream",
            name,
        ) ?: throw IllegalStateException(
            "Папка не разрешила создать файл. Выберите папку заново.",
        )
        resolver.openOutputStream(documentUri)?.use { stream ->
            stream.write(bytes)
            stream.flush()
        } ?: throw IllegalStateException("Не удалось открыть файл для записи")
        return documentUri.toString()
    }

    private fun readFile(uriString: String): ByteArray {
        val uri = Uri.parse(uriString)
        val input = activity.contentResolver.openInputStream(uri)
            ?: throw IllegalStateException("Не удалось открыть файл")
        return input.use { stream ->
            val output = ByteArrayOutputStream()
            stream.copyTo(output)
            output.toByteArray()
        }
    }

    private fun deleteFile(uriString: String): Boolean {
        val uri = Uri.parse(uriString)
        return DocumentsContract.deleteDocument(activity.contentResolver, uri)
    }

    private fun displayName(uri: Uri): String? {
        val resolver = activity.contentResolver
        val docUri = DocumentsContract.buildDocumentUriUsingTree(
            uri,
            DocumentsContract.getTreeDocumentId(uri),
        )
        return resolver.query(
            docUri,
            arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME),
            null,
            null,
            null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) cursor.getString(0) else null
        }
    }
}
