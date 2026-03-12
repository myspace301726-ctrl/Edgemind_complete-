package com.finaledgemind.final_edge_mind

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.*
import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import kotlinx.coroutines.*

class MainActivity : FlutterActivity() {
    private lateinit var pipeline: AiPipelineHandler
    private var sink: EventChannel.EventSink? = null

    // O6: Permissions needed for Agent tools
    private val toolPermissions = arrayOf(
        Manifest.permission.SEND_SMS,
        Manifest.permission.READ_CONTACTS,
        Manifest.permission.WRITE_CALENDAR,
        Manifest.permission.READ_CALENDAR,
    )

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pipeline = AiPipelineHandler(this) { token -> runOnUiThread { sink?.success(token) } }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.finaledgemind/ai_stream")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(a: Any?, s: EventChannel.EventSink?) { sink = s }
                override fun onCancel(a: Any?) { sink = null }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.finaledgemind/ai")
            .setMethodCallHandler { call, res ->
                when (call.method) {
                    "initialize", "warmUp" -> {
                        val config = call.argument<String>("promptConfig") ?: "{}"
                        pipeline.initialize(config) { res.success(it) }
                    }
                    "initNativeVLM" -> {
                        val m = call.argument<String>("modelPath") ?: ""
                        val p = call.argument<String>("projectorPath") ?: ""
                        pipeline.llmEngine.init(m, null)
                        res.success(true)
                    }
                    "generateResponse" -> {
                        pipeline.generateResponse(
                            call.argument("messages") ?: emptyList(), 
                            call.argument("imagePath"), 
                            call.argument("retrievedContext") ?: emptyList(), 
                            call.argument("systemPrompt") ?: "Assistant", 
                            (call.argument<Double>("temperature") ?: 0.7).toFloat(),
                            call.argument("sessionId")
                        )
                        res.success(null)
                    }
                    "queryDocuments" -> {
                        pipeline.queryDocuments(
                            call.argument("query") ?: "",
                            call.argument("topK") ?: 5,
                            call.argument("targetSessionId")
                        ) { runOnUiThread { res.success(it) } }
                    }
                    "indexDocument" -> {
                        val path = call.argument<String>("path") ?: ""
                        val mime = call.argument<String>("mimeType") ?: ""
                        val targetSessionId = call.argument<String>("targetSessionId")
                        // FEATURE: PDF, TXT, DOC, EXCEL Filtering
                        // Accept both standard MIME types AND the generic 'document' type
                        // (used by RagManagerScreen / FileProcessor). When 'document' is passed,
                        // the native DocumentIndexer infers the type from the file extension.
                        val allowed = listOf("application/pdf", "text/plain", "application/msword", "application/vnd.ms-excel", "application/vnd.openxmlformats-officedocument.wordprocessingml.document", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")
                        val ext = path.lowercase()
                        val isAllowedByMime = allowed.any { mime.contains(it) }
                        val isAllowedByExt = ext.endsWith(".pdf") || ext.endsWith(".txt") || ext.endsWith(".docx") || ext.endsWith(".doc") || ext.endsWith(".xlsx") || ext.endsWith(".xls")
                        val isGenericDocType = mime == "document"
                        
                        if (isAllowedByMime || (isGenericDocType && isAllowedByExt)) {
                            pipeline.indexDocument(path, mime, targetSessionId) { runOnUiThread { res.success(it) } }
                        } else {
                            Log.w("MainActivity", "indexDocument REJECTED: mime='$mime', path='$path'")
                            res.error("INVALID_TYPE", "Only PDF, TXT, DOC, EXCEL allowed. Got mime='$mime'", null)
                        }
                    }
                    "extractDocumentText" -> {
                        val path = call.argument<String>("path") ?: ""
                        val mime = call.argument<String>("mimeType") ?: ""
                        CoroutineScope(Dispatchers.IO).launch {
                            val text = pipeline.extractDocumentText(path, mime)
                            runOnUiThread { res.success(text) }
                        }
                    }
                    "searchWeb" -> pipeline.search.search(call.argument("query") ?: "") { runOnUiThread { res.success(it) } }
                    "resetCache" -> { pipeline.resetCache(); res.success(null) }
                    "cancelGeneration" -> { pipeline.resetCache(); res.success(null) }
                    "requestToolPermissions" -> {
                        val needed = toolPermissions.filter {
                            ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
                        }
                        if (needed.isEmpty()) {
                            res.success(true) // All already granted
                        } else {
                            ActivityCompat.requestPermissions(this, needed.toTypedArray(), 1001)
                            res.success(false) // Will be granted after user approves
                        }
                    }
                    "clearDocuments" -> { pipeline.clearDocuments { runOnUiThread { res.success(null) } } }
                    "clearSessionDocuments" -> { 
                        val sessionId = call.argument<String>("sessionId") ?: ""
                        pipeline.clearSessionDocuments(sessionId) { runOnUiThread { res.success(null) } } 
                    }
                    "getIndexedFiles" -> {
                        val sessionId = call.argument<String>("sessionId") ?: "_global_rag_folder_"
                        val files = pipeline.getIndexedFiles(sessionId)
                        res.success(files)
                    }
                    "deleteIndexedFile" -> {
                        val sessionId = call.argument<String>("sessionId") ?: "_global_rag_folder_"
                        val fileName = call.argument<String>("fileName") ?: ""
                        if (fileName.isNotEmpty()) {
                            pipeline.deleteFileByName(sessionId, fileName)
                            res.success(true)
                        } else {
                            res.error("INVALID", "fileName is required", null)
                        }
                    }
                    "startStt" -> { pipeline.stt.start { runOnUiThread { sink?.success("__STT__$it") } }; res.success(null) }
                    "stopStt" -> { pipeline.stt.stop(); res.success(null) }
                    "stopTts" -> { pipeline.tts.stop(); res.success(null) }
                    "speak" -> { pipeline.tts.speak(call.argument("text") ?: ""); res.success(null) }
                    "launchApp" -> {
                        val name = call.argument<String>("packageName")?.trim() ?: ""
                        if (name.isEmpty()) { res.success(false); return@setMethodCallHandler }

                        // 1. Try direct package launch
                        val directIntent = packageManager.getLaunchIntentForPackage(name)
                        if (directIntent != null) {
                            startActivity(directIntent)
                            res.success(true)
                        } else {
                            // 2. Search through all launchable apps
                            val mainIntent = android.content.Intent(android.content.Intent.ACTION_MAIN, null)
                            mainIntent.addCategory(android.content.Intent.CATEGORY_LAUNCHER)
                            val pkgAppsList = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU) {
                                packageManager.queryIntentActivities(mainIntent, android.content.pm.PackageManager.ResolveInfoFlags.of(0L))
                            } else {
                                packageManager.queryIntentActivities(mainIntent, 0)
                            }

                            // Fuzzy match by label or package suffix
                            val target = pkgAppsList.find { 
                                val label = it.loadLabel(packageManager).toString().lowercase()
                                val pkg = it.activityInfo.packageName.lowercase()
                                label.contains(name.lowercase()) || pkg.contains(name.lowercase()) || pkg.endsWith(".$name", true)
                            }

                            if (target != null) {
                                val launchIntent = packageManager.getLaunchIntentForPackage(target.activityInfo.packageName)
                                if (launchIntent != null) {
                                    startActivity(launchIntent)
                                    res.success(true)
                                } else res.success(false)
                            } else {
                                Log.w("MainActivity", "LaunchApp: No app found matching '$name'")
                                res.success(false)
                            }
                        }
                    }
                    else -> res.notImplemented()
                }
            }
    }
}