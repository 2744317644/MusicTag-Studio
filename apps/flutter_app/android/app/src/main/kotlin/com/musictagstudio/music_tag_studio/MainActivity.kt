package com.musictagstudio.music_tag_studio

import android.net.Uri
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.InputStream
import java.util.Locale

/**
 * Materializes SAF document handles into app-managed files. The tag engine
 * edits the managed copy; the original document is never modified.
 */
class MainActivity : FlutterActivity() {
    private val audioExtensions = setOf(
        "mp3", "flac", "m4a", "ogg", "opus", "wav", "ape", "aac",
    )
    private val reservedNames = setOf(
        "CON", "PRN", "AUX", "NUL",
        "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
        "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9",
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.musictagstudio.mobile_file_bridge",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "copyToManagedStorage" -> {
                    val uris = call.argument<List<String>>("uris")
                    val targetDir = call.argument<String>("targetDir")
                    if (uris == null || targetDir.isNullOrBlank()) {
                        result.error("bad_args", "uris and targetDir are required", null)
                        return@setMethodCallHandler
                    }
                    runIo(result) { copyUris(uris, File(targetDir)) }
                }

                "copyDirectoryToManagedStorage" -> {
                    val uri = call.argument<String>("uri")
                    val targetDir = call.argument<String>("targetDir")
                    if (uri.isNullOrBlank() || targetDir.isNullOrBlank()) {
                        result.error("bad_args", "uri and targetDir are required", null)
                        return@setMethodCallHandler
                    }
                    runIo(result) { copyDirectory(Uri.parse(uri), File(targetDir)) }
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun runIo(result: MethodChannel.Result, block: () -> List<String>) {
        Thread {
            try {
                val paths = block()
                runOnUiThread { result.success(paths) }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("copy_failed", error.message ?: "copy failed", null)
                }
            }
        }.start()
    }

    private fun copyUris(rawUris: List<String>, targetDir: File): List<String> {
        if (!targetDir.exists() && !targetDir.mkdirs()) {
            throw IllegalStateException("could not create ${targetDir.absolutePath}")
        }
        val paths = mutableListOf<String>()
        for (raw in rawUris) {
            val uri = Uri.parse(raw)
            val name = displayName(uri) ?: uri.lastPathSegment ?: "audio"
            val destination = uniqueFile(targetDir, sanitize(name))
            openInput(uri).use { input ->
                destination.outputStream().use { output -> input.copyTo(output) }
            }
            paths.add(destination.absolutePath)
        }
        return paths
    }

    private fun copyDirectory(treeUri: Uri, targetDir: File): List<String> {
        if (treeUri.scheme == "file") {
            val root = File(treeUri.path ?: throw IllegalArgumentException("no path"))
            val paths = mutableListOf<String>()
            copyFileTree(root, targetDir, paths)
            return paths
        }
        if (!targetDir.exists() && !targetDir.mkdirs()) {
            throw IllegalStateException("could not create ${targetDir.absolutePath}")
        }
        val rootId = DocumentsContract.getTreeDocumentId(treeUri)
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, rootId)
        val paths = mutableListOf<String>()
        walkTree(treeUri, childrenUri, targetDir, paths, 0)
        return paths
    }

    private fun walkTree(
        treeUri: Uri,
        childrenUri: Uri,
        targetDir: File,
        paths: MutableList<String>,
        depth: Int,
    ) {
        if (depth > 16 || paths.size >= 5000) return
        val cursor = contentResolver.query(
            childrenUri,
            arrayOf(
                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                DocumentsContract.Document.COLUMN_MIME_TYPE,
            ),
            null,
            null,
            null,
        ) ?: return
        try {
            while (cursor.moveToNext()) {
                val documentId = cursor.getString(0)
                val name = cursor.getString(1) ?: continue
                val mime = cursor.getString(2)
                val childUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, documentId)
                if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                    val childDir = File(targetDir, sanitize(name))
                    childDir.mkdirs()
                    walkTree(
                        treeUri,
                        DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, documentId),
                        childDir,
                        paths,
                        depth + 1,
                    )
                } else if (isAudio(name)) {
                    val destination = uniqueFile(targetDir, sanitize(name))
                    openInput(childUri).use { input ->
                        destination.outputStream().use { output -> input.copyTo(output) }
                    }
                    paths.add(destination.absolutePath)
                }
            }
        } finally {
            cursor.close()
        }
    }

    private fun copyFileTree(root: File, targetDir: File, paths: MutableList<String>) {
        if (!root.isDirectory || paths.size >= 5000) return
        root.listFiles()?.forEach { entry ->
            if (entry.isDirectory) {
                val childDir = File(targetDir, sanitize(entry.name))
                childDir.mkdirs()
                copyFileTree(entry, childDir, paths)
            } else if (isAudio(entry.name)) {
                val destination = uniqueFile(targetDir, sanitize(entry.name))
                entry.inputStream().use { input ->
                    destination.outputStream().use { output -> input.copyTo(output) }
                }
                paths.add(destination.absolutePath)
            }
        }
    }

    private fun displayName(uri: Uri): String? {
        if (uri.scheme == "file") return File(uri.path ?: return null).name
        contentResolver.query(
            uri,
            arrayOf(OpenableColumns.DISPLAY_NAME),
            null,
            null,
            null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) return cursor.getString(0)
        }
        return uri.lastPathSegment
    }

    private fun openInput(uri: Uri): InputStream {
        if (uri.scheme == "content") {
            return contentResolver.openInputStream(uri)
                ?: throw IllegalStateException("cannot open $uri")
        }
        val path = uri.path ?: throw IllegalArgumentException("no path for $uri")
        return FileInputStream(File(path))
    }

    private fun isAudio(name: String): Boolean {
        val extension = name.substringAfterLast('.', "").lowercase(Locale.ROOT)
        return extension in audioExtensions
    }

    private fun sanitize(raw: String): String {
        var name = raw.replace(Regex("[\\\\/:*?\"<>|\\u0000-\\u001F]"), "_")
            .trim()
            .trimEnd('.', ' ')
        if (name.isEmpty()) name = "audio"
        if (name.length > 120) {
            val extension = name.substringAfterLast('.', "").take(10)
            val stem = name.substringBeforeLast('.', name).take(120 - extension.length - 1)
            name = if (extension.isEmpty()) stem else "$stem.$extension"
        }
        val base = name.substringBeforeLast('.', name).uppercase(Locale.ROOT)
        if (base in reservedNames) name = "_$name"
        return name
    }

    private fun uniqueFile(dir: File, name: String): File {
        var candidate = File(dir, name)
        if (!candidate.exists()) return candidate
        val extension = name.substringAfterLast('.', "")
        val stem = name.substringBeforeLast('.', name)
        var index = 1
        while (candidate.exists()) {
            val suffix = if (extension.isEmpty()) "-$index" else "-$index.$extension"
            candidate = File(dir, "$stem$suffix")
            index += 1
        }
        return candidate
    }
}
