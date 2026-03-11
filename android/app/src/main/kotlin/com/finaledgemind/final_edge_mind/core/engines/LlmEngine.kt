package com.finaledgemind.final_edge_mind.core.engines

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.Log
import com.google.ai.edge.litertlm.Backend
import com.google.ai.edge.litertlm.Content
import com.google.ai.edge.litertlm.Contents
import com.google.ai.edge.litertlm.Conversation
import com.google.ai.edge.litertlm.ConversationConfig
import com.google.ai.edge.litertlm.Engine
import com.google.ai.edge.litertlm.EngineConfig
import com.google.ai.edge.litertlm.Message
import com.google.ai.edge.litertlm.MessageCallback
import com.google.ai.edge.litertlm.SamplerConfig
import kotlinx.coroutines.suspendCancellableCoroutine
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import org.json.JSONObject

/**
 * LlmEngine ONLY handles initializing the LiteRT model and streaming tokens.
 * It does NOT calculate RAG chunks, parse tools, or format conversations.
 */
class LlmEngine(
    private val context: Context,
    private val onToken: (String) -> Unit
) {
    private var engine: Engine? = null
    @Volatile private var isInitialized = false

    private val sessionConversations = ConcurrentHashMap<String, Conversation>()
    private var activeConversation: Conversation? = null
    private var lastSystemPrompt: String? = null
    private var loadedModelName: String = ""
    private var pendingModelPath: String? = null

    val isModelLoaded: Boolean get() = isInitialized
    val modelName: String get() = loadedModelName

    fun load() {
        if (isInitialized && engine != null) return
        
        val baseDir = File(context.dataDir, "app_flutter")
        val modelDir = File(baseDir, "em_models")
        if (!modelDir.exists()) modelDir.mkdirs()

        val modelFile = modelDir.listFiles()
            ?.sortedByDescending {
                when {
                    it.path.lowercase().endsWith(".litertlm") -> 2
                    it.path.lowercase().endsWith(".task") -> 1
                    it.path.lowercase().endsWith(".tflite") -> 0
                    else -> -1
                }
            }
            ?.firstOrNull {
                val p = it.path.lowercase()
                p.endsWith(".litertlm") || p.endsWith(".task") || p.endsWith(".tflite")
            }

        if (modelFile != null) {
            pendingModelPath = modelFile.absolutePath
            Log.i("LlmEngine", "Model found: ${modelFile.name}. Loading deferred until first inference.")
        } else {
            Log.w("LlmEngine", "No model file found in em_models directory.")
        }
    }

    fun ensureInitialized(promptConfig: JSONObject? = null) {
        if (isInitialized && engine != null) return
        if (pendingModelPath == null) {
            Log.w("LlmEngine", "ensureInitialized: pendingModelPath is null, calling load() as fallback")
            load()
        }
        val path = pendingModelPath
        if (path != null) {
            Log.i("LlmEngine", "Lazy-loading LLM now (first inference request)...")
            onToken("\n[System: Loading AI model, please wait...]\n")
            init(path, promptConfig)
        }
    }

    fun init(modelPath: String, promptConfig: JSONObject? = null) {
        if (isInitialized) return
        try {
            val file = File(modelPath)
            if (!file.exists()) {
                onToken("\n[System Error: Model file missing at: $modelPath]\n")
                return
            }

            Log.i("LlmEngine", "Initializing LiteRT-LM Engine with: ${file.name}")
            loadedModelName = file.name.lowercase()

            val engineConfig = EngineConfig(
                modelPath = modelPath,
                backend = Backend.CPU,
                maxNumTokens = 8192,
                cacheDir = context.cacheDir.path
            )
            engine = Engine(engineConfig)
            engine!!.initialize()

            isInitialized = true
            Log.i("LlmEngine", "LiteRT-LM Engine Initialized Successfully!")
            
            val greeting = promptConfig?.optJSONObject("personalities")?.optString("default", "AI Engine Initialized Successfully!") ?: "AI Engine Initialized Successfully!"
            onToken("\n[System: $greeting]\n")
        } catch (e: Throwable) {
            val err = "Failed to initialize LiteRT-LM: ${e.message}"
            Log.e("LlmEngine", err, e)
            onToken("\n[System Error: $err]\n")
        }
    }

    private fun createFreshConversation(systemPrompt: String, temperature: Float): Conversation {
        Log.i("LlmEngine", "Creating fresh conversation. Prompt length: ${systemPrompt.length}")
        closeActiveConversation()

        val convConfig = ConversationConfig(
            samplerConfig = SamplerConfig(
                topK = 40,
                topP = 0.95,
                temperature = temperature.toDouble()
            ),
            systemInstruction = Contents.of(
                mutableListOf<Content>(Content.Text(systemPrompt))
            )
        )
        val conv = engine!!.createConversation(convConfig)
        activeConversation = conv
        lastSystemPrompt = systemPrompt
        Log.d("LlmEngine", "Created fresh conversation")
        return conv
    }

    fun getOrCreateConversation(sessionKey: String, systemPrompt: String, temperature: Float): Conversation {
        val existing = activeConversation
        if (existing != null && lastSystemPrompt == systemPrompt) {
            Log.d("LlmEngine", "Reusing active conversation for '$sessionKey'")
            return existing
        }
        return createFreshConversation(systemPrompt, temperature)
    }

    private fun closeActiveConversation() {
        activeConversation?.let {
            try { it.close() } catch (_: Exception) {}
            activeConversation = null
        }
        sessionConversations.clear()
    }

    suspend fun sendMessageStreaming(conv: Conversation, contents: List<Content>, interceptToken: ((String) -> Unit)? = null): String =
        suspendCancellableCoroutine { cont ->
            val sb = StringBuilder()

            conv.sendMessageAsync(
                Contents.of(contents.toMutableList()),
                object : MessageCallback {
                    override fun onMessage(message: Message) {
                        val token = message.toString()
                        sb.append(token)
                        if (interceptToken != null) {
                            interceptToken(token)
                        } else {
                            onToken(token)
                        }
                    }

                    override fun onDone() {
                        cont.resume(sb.toString())
                    }

                    override fun onError(throwable: Throwable) {
                        Log.e("LlmEngine", "Inference error: ${throwable.message}", throwable)
                        cont.resumeWithException(throwable)
                    }
                }
            )
        }

    fun closeSession(sessionKey: String = "chat_session") {
        sessionConversations.remove(sessionKey)?.let {
            try { it.close() } catch (_: Exception) {}
            Log.d("LlmEngine", "Closed session: $sessionKey")
        }
    }

    fun resetCache() {
        sessionConversations.values.forEach { try { it.close() } catch (_: Exception) {} }
        sessionConversations.clear()
        lastSystemPrompt = null
        Log.d("LlmEngine", "All session caches cleared")
    }

    fun loadImageContent(imagePath: String): Content? {
        return try {
            val imageFile = File(imagePath)
            if (!imageFile.exists()) {
                Log.w("LlmEngine", "Image file not found: $imagePath")
                return null
            }

            val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(imageFile.absolutePath, options)

            val maxDim = maxOf(options.outWidth, options.outHeight)
            var sampleSize = 1
            while (maxDim / sampleSize > 512) { sampleSize *= 2 }

            val decodeOptions = BitmapFactory.Options().apply { inSampleSize = sampleSize }
            val bitmap = BitmapFactory.decodeFile(imageFile.absolutePath, decodeOptions)
            if (bitmap == null) return null

            val stream = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.JPEG, 80, stream)
            val imageBytes = stream.toByteArray()
            bitmap.recycle()
            stream.close()

            Content.ImageBytes(imageBytes)
        } catch (e: Exception) {
            Log.e("LlmEngine", "Error loading image: ${e.message}", e)
            null
        }
    }
}
