package com.finaledgemind.final_edge_mind.core.engines

import android.content.Context
import android.util.Log
import android.util.LruCache
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.text.textembedder.TextEmbedder

/**
 * On-device text embedding engine using MediaPipe TextEmbedder.
 * Used to embed document chunks and queries for vector search.
 * 
 * O1 Optimization: LRU cache (128 entries) avoids re-computing embeddings
 * for repeated or similar queries.
 * 
 * LAZY LOADING: The TextEmbedder model is NOT loaded at construction time.
 * It is loaded on the first call to embed(). This keeps ~50MB of heap free
 * for Knowledge Base operations until embeddings are actually needed.
 */
class EmbeddingEngine(private val context: Context) {

    private var embedder: TextEmbedder? = null
    @Volatile private var isLoaded = false
    private val tag = "EmbeddingEngine"

    // O1: LRU cache — holds up to 128 embeddings (~512KB total)
    private val embeddingCache = LruCache<String, FloatArray>(128)
    private var cacheHits = 0
    private var cacheMisses = 0

    companion object {
        private const val MODEL_ASSET = "universal_sentence_encoder.tflite"
    }

    /** Load the TextEmbedder model. Thread-safe, called lazily on first embed(). */
    @Synchronized
    private fun ensureLoaded() {
        if (isLoaded) return

        val processors = Runtime.getRuntime().availableProcessors()
        val threadCount = if (processors >= 4) 4 else processors

        try {
            // First attempt: GPU Delegate
            val gpuBase = BaseOptions.builder()
                .setModelAssetPath(MODEL_ASSET)
                .setDelegate(com.google.mediapipe.tasks.core.Delegate.GPU)
                .build()
                
            val gpuOpts = TextEmbedder.TextEmbedderOptions.builder()
                .setBaseOptions(gpuBase)
                .setQuantize(false)
                .build()
                
            embedder = TextEmbedder.createFromOptions(context, gpuOpts)
            Log.i(tag, "TextEmbedder ready [BACKEND: GPU]")
            
        } catch (e: Exception) {
            Log.w(tag, "GPU Delegate failed: ${e.message}. Falling back to CPU with $threadCount threads.")
            try {
                val cpuBase = BaseOptions.builder()
                    .setModelAssetPath(MODEL_ASSET)
                    .setDelegate(com.google.mediapipe.tasks.core.Delegate.CPU)
                    .build()

                val cpuOpts = TextEmbedder.TextEmbedderOptions.builder()
                    .setBaseOptions(cpuBase)
                    .setQuantize(false)
                    .build()

                embedder = TextEmbedder.createFromOptions(context, cpuOpts)
                Log.i(tag, "TextEmbedder ready [BACKEND: CPU, Threads: $threadCount]")
            } catch (cpuError: Exception) {
                Log.e(tag, "CPU Fallback also failed: ${cpuError.message}. Using hash fallback.")
            }
        }

        isLoaded = true
    }

    /**
     * Embed [text] → FloatArray.
     * O1: Returns cached result if available, otherwise computes and caches.
     * Lazy: Loads the model on first call.
     */
    fun embed(text: String): FloatArray {
        // Lazy load the model
        ensureLoaded()

        // O1: Check cache first
        val cacheKey = text.trim().take(512) // Normalize key length
        val cached = embeddingCache.get(cacheKey)
        if (cached != null) {
            cacheHits++
            if (cacheHits % 50 == 0) {
                Log.d(tag, "Cache stats: hits=$cacheHits, misses=$cacheMisses, ratio=${(cacheHits * 100 / (cacheHits + cacheMisses))}%")
            }
            return cached
        }

        cacheMisses++

        val result = try {
            val embedResult = embedder?.embed(text)
            embedResult?.embeddingResult()?.embeddings()?.firstOrNull()
                ?.floatEmbedding()
                ?: hashFallback(text)
        } catch (e: Exception) {
            Log.w(tag, "embed error: ${e.message}")
            hashFallback(text)
        }

        // O1: Store in cache
        embeddingCache.put(cacheKey, result)
        return result
    }

    /** Clear the embedding cache (e.g., when model changes) */
    fun clearCache() {
        embeddingCache.evictAll()
        cacheHits = 0
        cacheMisses = 0
        Log.d(tag, "Embedding cache cleared")
    }

    /** Deterministic mock vector for dev/fallback */
    private fun hashFallback(text: String): FloatArray {
        val arr = FloatArray(128)
        text.forEachIndexed { i, c ->
            arr[i % 128] += c.code.toFloat()
        }
        val norm = kotlin.math.sqrt(arr.map { it * it }.sum()).coerceAtLeast(1e-6f)
        return FloatArray(128) { arr[it] / norm }
    }

    fun close() { embedder?.close() }
}
