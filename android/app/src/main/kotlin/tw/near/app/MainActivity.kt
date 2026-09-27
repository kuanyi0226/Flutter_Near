package tw.near.app

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    companion object {
        private const val MODEL_CHANNEL = "tw.near.app/open_nsfw2_model"
        private const val MODEL_ASSET = "models/OpenNSFW2.tflite"
        private const val MODEL_FILE = "OpenNSFW2-v1.tflite"
        private const val MODEL_SHA256 =
            "17922c0b55f9e6f5c2bfb5189519b4eb7fa48cb0fc1c16459a0e564e29f1a828"
        private const val MAX_MODEL_BYTES = 20L * 1024L * 1024L
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MODEL_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "prepareBundledModel" -> runModelTask(result) {
                        prepareBundledModel()
                    }
                    "downloadFallbackModel" -> {
                        val url = call.argument<String>("url")
                        if (url.isNullOrBlank()) {
                            result.error("INVALID_URL", "Missing fallback model URL", null)
                            return@setMethodCallHandler
                        }
                        runModelTask(result) { downloadFallbackModel(url) }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun runModelTask(
        result: MethodChannel.Result,
        task: () -> String,
    ) {
        Thread {
            try {
                val path = task()
                mainHandler.post { result.success(path) }
            } catch (error: Throwable) {
                mainHandler.post {
                    result.error(
                        "MODEL_PREPARATION_FAILED",
                        error.message ?: "Unable to prepare OpenNSFW2 model",
                        null,
                    )
                }
            }
        }.start()
    }

    private fun prepareBundledModel(): String {
        val target = modelFile()
        if (isValidModel(target)) return target.absolutePath

        target.parentFile?.mkdirs()
        val temporary = File(target.parentFile, "$MODEL_FILE.tmp")
        temporary.delete()
        assets.open(MODEL_ASSET).use { input ->
            FileOutputStream(temporary).use { output -> input.copyTo(output) }
        }
        return installVerifiedModel(temporary, target)
    }

    private fun downloadFallbackModel(downloadUrl: String): String {
        val target = modelFile()
        if (isValidModel(target)) return target.absolutePath

        target.parentFile?.mkdirs()
        val temporary = File(target.parentFile, "$MODEL_FILE.download")
        temporary.delete()
        val connection = URL(downloadUrl).openConnection() as HttpURLConnection
        try {
            connection.connectTimeout = 15_000
            connection.readTimeout = 90_000
            connection.instanceFollowRedirects = true
            connection.setRequestProperty("Accept", "application/octet-stream")
            val status = connection.responseCode
            if (status !in 200..299) {
                throw IllegalStateException("Model download failed with HTTP $status")
            }
            val contentLength = connection.contentLengthLong
            if (contentLength > MAX_MODEL_BYTES) {
                throw IllegalStateException("Model file exceeds the allowed size")
            }
            connection.inputStream.use { input ->
                FileOutputStream(temporary).use { output ->
                    val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                    var total = 0L
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        total += read
                        if (total > MAX_MODEL_BYTES) {
                            throw IllegalStateException("Model file exceeds the allowed size")
                        }
                        output.write(buffer, 0, read)
                    }
                }
            }
            return installVerifiedModel(temporary, target)
        } finally {
            connection.disconnect()
            if (temporary.exists()) temporary.delete()
        }
    }

    private fun installVerifiedModel(source: File, target: File): String {
        if (!isValidModel(source)) {
            source.delete()
            throw IllegalStateException("OpenNSFW2 model checksum mismatch")
        }
        if (target.exists() && !target.delete()) {
            throw IllegalStateException("Unable to replace the local OpenNSFW2 model")
        }
        if (!source.renameTo(target)) {
            source.copyTo(target, overwrite = true)
            source.delete()
        }
        if (!isValidModel(target)) {
            target.delete()
            throw IllegalStateException("Stored OpenNSFW2 model checksum mismatch")
        }
        return target.absolutePath
    }

    private fun modelFile(): File = File(File(filesDir, "models"), MODEL_FILE)

    private fun isValidModel(file: File): Boolean {
        if (!file.isFile || file.length() <= 1024L || file.length() > MAX_MODEL_BYTES) {
            return false
        }
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        val actual = digest.digest().joinToString("") { "%02x".format(it) }
        return actual == MODEL_SHA256
    }
}
