package com.grooveforge.grooveforge

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Opens and saves `.gf` project files through Android's document picker.
 *
 * file_picker did this before, and two things went wrong:
 *
 * - It announced the project as `*` `/` `*` (its content sniffer reads the
 *   JSON as plain text). Android then cannot tell that ".gf" is the
 *   extension, so saving "project.gf" next to an existing one produced
 *   "project.gf (1)", a file the app's own Open dialog no longer offers.
 *   Announced as `application/octet-stream`, the extension is kept and a
 *   clash gives "project (1).gf".
 * - It kept no access to the file it wrote, so a project could not be saved
 *   again in place. Here the picker's grant is made persistent, and
 *   [write] overwrites a project the user opened or saved before.
 *
 * Writes use mode "wt": plain "w" does not truncate on every provider, and
 * a shorter project written over a longer one would leave the old tail
 * behind, which is no longer valid JSON.
 */
class ProjectDocumentPlugin(private val activity: Activity) :
    MethodChannel.MethodCallHandler {

    companion object {
        const val METHOD_CHANNEL = "com.grooveforge/project_document"
        private const val TAG = "GrooveForgeProject"
        private const val REQUEST_CREATE = 0x6F01
        private const val REQUEST_OPEN = 0x6F02
        private const val MIME = "application/octet-stream"
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    /** The call waiting for the picker to come back, if any. */
    private var pending: MethodChannel.Result? = null

    /** The bytes to write once the user has chosen where. */
    private var pendingBytes: ByteArray? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "create" -> create(call, result)
            "open" -> open(result)
            "write" -> write(call, result)
            else -> result.notImplemented()
        }
    }

    /** Asks where to save a new project, then writes it there. */
    private fun create(call: MethodCall, result: MethodChannel.Result) {
        if (!claim(result)) return
        pendingBytes = call.argument<ByteArray>("bytes")
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = MIME
            putExtra(Intent.EXTRA_TITLE, call.argument<String>("fileName"))
        }
        activity.startActivityForResult(intent, REQUEST_CREATE)
    }

    /**
     * Asks for a project to open. Any file is offered, not just "*.gf", so
     * projects saved as "project.gf (1)" by earlier versions open too; the
     * app checks the content.
     */
    private fun open(result: MethodChannel.Result) {
        if (!claim(result)) return
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
        }
        activity.startActivityForResult(intent, REQUEST_OPEN)
    }

    /** Overwrites the project at a uri this app was granted before. */
    private fun write(call: MethodCall, result: MethodChannel.Result) {
        val uri = Uri.parse(call.argument<String>("uri"))
        val bytes = call.argument<ByteArray>("bytes") ?: ByteArray(0)
        Thread {
            val ok = try {
                writeBytes(uri, bytes)
                true
            } catch (e: Exception) {
                Log.e(TAG, "write failed", e)
                false
            }
            mainHandler.post { result.success(ok) }
        }.start()
    }

    /**
     * Handles the picker's answer. Returns true when the request was ours,
     * so the activity does not hand it to anyone else.
     */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CREATE && requestCode != REQUEST_OPEN) return false
        val result = pending ?: return true
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            pendingBytes = null
            result.success(null)
            return true
        }
        keepAccess(uri)
        val bytes = pendingBytes
        pendingBytes = null
        // File I/O off the platform thread: a cloud provider can be slow.
        Thread {
            val outcome = try {
                if (requestCode == REQUEST_CREATE) {
                    writeBytes(uri, bytes ?: ByteArray(0))
                    mapOf("uri" to uri.toString(), "name" to displayName(uri))
                } else {
                    val name = displayName(uri)
                    mapOf(
                        "uri" to uri.toString(),
                        "name" to name,
                        "path" to copyToCache(uri, name),
                    )
                }
            } catch (e: Exception) {
                Log.e(TAG, "project document failed", e)
                null
            }
            mainHandler.post {
                if (outcome != null) {
                    result.success(outcome)
                } else {
                    result.error("IO_FAILED", "could not access the project", null)
                }
            }
        }.start()
        return true
    }

    /** Takes the pending slot, or refuses a second picker over the first. */
    private fun claim(result: MethodChannel.Result): Boolean {
        if (pending != null) {
            result.error("ALREADY_ACTIVE", "a project picker is already open", null)
            return false
        }
        pending = result
        return true
    }

    /** Keeps read and write access to [uri] across restarts, where allowed. */
    private fun keepAccess(uri: Uri) {
        try {
            activity.contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        } catch (e: SecurityException) {
            // Some providers grant only for this session; saving in place
            // then works until the app is closed.
            Log.w(TAG, "no persistent access to $uri", e)
        }
    }

    private fun writeBytes(uri: Uri, bytes: ByteArray) {
        val stream = activity.contentResolver.openOutputStream(uri, "wt")
            ?: throw IllegalStateException("no output stream for $uri")
        stream.use { it.write(bytes) }
    }

    /** The file's name as the user sees it, e.g. "project.gf". */
    private fun displayName(uri: Uri): String {
        activity.contentResolver.query(
            uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                val name = cursor.getString(0)
                if (!name.isNullOrEmpty()) return name
            }
        }
        return uri.lastPathSegment ?: "project.gf"
    }

    /** Copies the opened project into the cache, where Dart reads it. */
    private fun copyToCache(uri: Uri, name: String): String {
        val dir = File(activity.cacheDir, "opened_projects").apply { mkdirs() }
        val target = File(dir, name.replace('/', '_'))
        val input = activity.contentResolver.openInputStream(uri)
            ?: throw IllegalStateException("no input stream for $uri")
        input.use { src -> target.outputStream().use { src.copyTo(it) } }
        return target.absolutePath
    }
}
