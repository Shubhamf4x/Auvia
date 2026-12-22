package com.auvia.app

import android.app.Activity
import android.app.UiModeManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import com.google.android.gms.common.moduleinstall.ModuleInstall
import com.google.mlkit.vision.documentscanner.GmsDocumentScannerOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private lateinit var phone: MethodChannel
    private var scan: MethodChannel.Result? = null
    private val safeWork = Executors.newSingleThreadExecutor()
    private val scanner by lazy {
        GmsDocumentScanning.getClient(
            GmsDocumentScannerOptions.Builder()
                .setGalleryImportAllowed(true)
                .setPageLimit(20)
                .setResultFormats(
                    GmsDocumentScannerOptions.RESULT_FORMAT_JPEG,
                    GmsDocumentScannerOptions.RESULT_FORMAT_PDF,
                )
                .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_FULL)
                .build()
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "auvia/appearance").setMethodCallHandler { call, result ->
            if (call.method != "setLight") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                getSystemService(UiModeManager::class.java).setApplicationNightMode(
                    if (call.arguments == true) UiModeManager.MODE_NIGHT_NO
                    else UiModeManager.MODE_NIGHT_YES
                )
            }
            result.success(null)
        }
        MethodChannel(messenger, "auvia/safe").setMethodCallHandler { call, result ->
            val name = call.argument<String>("name")!!
            val text = call.argument<String>("text")
            safeWork.execute {
                val outcome = runCatching {
                    when (call.method) {
                        "read" -> Safe.read(applicationContext, name)
                        else -> Safe.write(applicationContext, name, text).let { null }
                    }
                }
                runOnUiThread {
                    outcome.fold(result::success) {
                        result.error("safe", it.javaClass.simpleName, null)
                    }
                }
            }
        }
        phone = MethodChannel(messenger, "auvia/phone")
        phone.setMethodCallHandler { call, result ->
            when (call.method) {
                "agenda" -> {
                    Agenda.save(this, call.arguments as String)
                    result.success(null)
                }
                "alerts" -> result.success(
                    mapOf(
                        "allowed" to
                            NotificationManagerCompat.from(this).areNotificationsEnabled(),
                        "onTime" to Agenda.isOnTime(this),
                    )
                )
                "allowOnTime" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        startActivity(
                            Intent(
                                Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                Uri.fromParts("package", packageName, null),
                            )
                        )
                    }
                    result.success(null)
                }
                "route" -> result.success(takeRoute(intent))
                "scan" -> scanPages(result)
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        safeWork.shutdown()
        super.onDestroy()
    }

    private fun takeRoute(intent: Intent): String? {
        val data = intent.data ?: return null
        intent.data = null
        return if (data.scheme == "auvia") data.schemeSpecificPart else null
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        takeRoute(intent)?.let { phone.invokeMethod("open", it) }
    }

    private fun scanPages(result: MethodChannel.Result) {
        if (scan != null) return result.error("busy", null, null)
        scan = result
        scanner.getStartScanIntent(this)
            .addOnSuccessListener {
                startIntentSenderForResult(it, SCAN_REQUEST, null, 0, 0, 0)
            }
            .addOnFailureListener {
                scan = null
                result.error("unavailable", it.message, null)
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != SCAN_REQUEST) return
        val result = scan ?: return
        scan = null
        val scanned = GmsDocumentScanningResult.fromActivityResultIntent(data)
        val pages = scanned?.pages
        if (resultCode != Activity.RESULT_OK || pages.isNullOrEmpty()) {
            finishWithoutPages(result)
            return
        }
        Thread {
            val outcome = runCatching {
                mapOf(
                    "pages" to pages.mapIndexed { index, page ->
                        copy(page.imageUri, "page$index.jpg")
                    },
                    "pdf" to scanned.pdf?.let { copy(it.uri, "pages.pdf") },
                )
            }
            runOnUiThread {
                outcome.fold(result::success) { result.error("failed", it.message, null) }
            }
        }.start()
    }

    private fun finishWithoutPages(result: MethodChannel.Result) {
        ModuleInstall.getClient(this).areModulesAvailable(scanner)
            .addOnSuccessListener {
                if (it.areModulesAvailable()) result.success(null)
                else result.error("unavailable", null, null)
            }
            .addOnFailureListener { result.error("unavailable", it.message, null) }
    }

    private fun copy(uri: Uri, name: String): String {
        val file = File(cacheDir, "scan/$name")
        file.parentFile?.mkdirs()
        contentResolver.openInputStream(uri)!!.use { input ->
            file.outputStream().use(input::copyTo)
        }
        return file.path
    }

    private companion object {
        const val SCAN_REQUEST = 7201
    }
}
