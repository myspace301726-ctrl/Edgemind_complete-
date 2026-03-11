package com.finaledgemind.final_edge_mind

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.Log
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.imageembedder.ImageEmbedder
import com.google.mediapipe.framework.image.BitmapImageBuilder

/**
 * GPU-accelerated image encoder using MediaPipe ImageEmbedder.
 * Produces a FloatArray embedding that is passed as context to the LLM.
 */
class MediaPipeVisionEncoder(private val context: Context) {

    private var embedder: ImageEmbedder? = null
    private val tag = "VisionEncoder"

    companion object {
        // MediaPipe MobileNet image embedder model (bundled in assets or downloaded)
        private const val MODEL_ASSET = "mobilenet_v3_small.tflite"
    }

    init {
        try {
            val baseOptions = BaseOptions.builder()
                .setModelAssetPath(MODEL_ASSET)
                .build()

            val options = ImageEmbedder.ImageEmbedderOptions.builder()
                .setBaseOptions(baseOptions)
                .setQuantize(false)
                .build()

            embedder = ImageEmbedder.createFromOptions(context, options)
            Log.i(tag, "Vision encoder ready (GPU)")
        } catch (e: Exception) {
            Log.w(tag, "GPU delegate unavailable, falling back to CPU: ${e.message}")
            try {
                val baseOptions = BaseOptions.builder()
                    .setModelAssetPath(MODEL_ASSET)
                    .build()
                val options = ImageEmbedder.ImageEmbedderOptions.builder()
                    .setBaseOptions(baseOptions)
                    .build()
                embedder = ImageEmbedder.createFromOptions(context, options)
                Log.i(tag, "Vision encoder ready (CPU fallback)")
            } catch (e2: Exception) {
                Log.e(tag, "Vision encoder unavailable: ${e2.message}")
            }
        }
    }

    /**
     * Encode [imagePath] → FloatArray embedding.
     * Returns null if encoder unavailable or image cannot be read.
     */
    fun encode(imagePath: String): FloatArray? {
        return try {
            val bitmap = BitmapFactory.decodeFile(imagePath)
                ?.let { Bitmap.createScaledBitmap(it, 224, 224, true) }
                ?: return null

            val mpImage = BitmapImageBuilder(bitmap).build()
            val result = embedder?.embed(mpImage) ?: return null

            result.embeddingResult().embeddings().firstOrNull()
                ?.floatEmbedding()
        } catch (e: Exception) {
            Log.e(tag, "encode failed: ${e.message}")
            null
        }
    }

    fun close() { embedder?.close() }
}
