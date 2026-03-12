package com.finaledgemind.final_edge_mind.domain.services

import android.util.Log
import com.finaledgemind.final_edge_mind.core.engines.DocumentParser
import com.finaledgemind.final_edge_mind.core.engines.EmbeddingEngine
import com.finaledgemind.final_edge_mind.core.engines.SemanticChunker
import com.finaledgemind.final_edge_mind.core.engines.VectorStore
import java.io.File
import java.security.MessageDigest

class RagService(
    private val documentParser: DocumentParser,
    private val chunker: SemanticChunker,
    private val embedding: EmbeddingEngine,
    private val store: VectorStore
) {
    companion object {
        private const val TAG = "RagService"
    }

    suspend fun extractTextDirect(path: String, mimeType: String, isRagMode: Boolean = false): String {
        return documentParser.extractText(path, mimeType, isRagMode)
    }

    suspend fun indexFile(path: String, mimeType: String, targetSessionId: String? = null, isRagMode: Boolean = false): String {
        return try {
            val file = File(path)
            if (!file.exists()) return "ERROR: File not found"
            
            val fileName = file.name
            val sessionId = targetSessionId ?: VectorStore.GLOBAL_RAG_SESSION_ID

            // Log warning if embedding model failed to load (but don't block indexing)
            if (embedding.isUsingFallback) {
                Log.w(TAG, "WARNING: Embedding model using hash fallback. Search quality may be degraded.")
            }

            // 1. Calculate SHA-256 hash of the file
            val currentHash = calculateFileHash(file)
            if (currentHash == null) {
                Log.w(TAG, "Could not hash file: $path")
            }

            // 2. Check if this file is already indexed with the same hash
            if (currentHash != null) {
                val storedHash = store.getStoredHash(sessionId, fileName)
                if (storedHash != null) {
                    if (storedHash == currentHash) {
                        Log.i(TAG, "SKIP: '$fileName' already indexed (hash match)")
                        return "SKIPPED"
                    } else {
                        Log.i(TAG, "REPLACE: '$fileName' changed, re-indexing...")
                        store.deleteFileByName(sessionId, fileName)
                        store.removeFileHash(sessionId, fileName)
                    }
                }
            }

            // 3. Extract text
            val text = documentParser.extractText(path, mimeType, isRagMode)
            if (text.isBlank()) {
                Log.w(TAG, "No text extracted from $path")
                return "EMPTY: Could not extract text from '${fileName}'. The file may be encrypted, image-only, or in an unsupported format."
            }

            // 4. Chunk and embed
            val parentChunks = chunker.chunkText(text, fileName)
            if (parentChunks.isEmpty()) return "EMPTY"
            
            Log.i(TAG, "Indexing ${parentChunks.size} Parent chunks from $path")

            var totalChildren = 0
            parentChunks.forEach { docChunk ->
                docChunk.childChunks.forEach { childText ->
                    val vec = embedding.embed(childText)
                    val combinedContent = "[Source: $fileName]\n$childText"
                    store.insert(sessionId, combinedContent, vec)
                    totalChildren++
                }
            }
            Log.i(TAG, "Indexed $totalChildren Child chunks into VectorStore.")

            // 5. Register the hash for future dedup
            if (currentHash != null) {
                store.registerFileHash(sessionId, fileName, currentHash, totalChildren)
            }

            "INDEXED"
        } catch (e: Throwable) {
            Log.e(TAG, "Indexing failed for $path", e)
            "ERROR: ${e.message ?: e.javaClass.simpleName}"
        }
    }

    fun query(query: String, topK: Int, targetSessionId: String? = null): List<String> {
        val vector = embedding.embed(query)
        return store.query(query, vector, topK, targetSessionId).map { it.content }
    }

    fun getIndexedFiles(sessionId: String): List<String> {
        return store.getIndexedFiles(sessionId)
    }

    fun deleteFileByName(sessionId: String, fileName: String) {
        store.deleteFileByName(sessionId, fileName)
        store.removeFileHash(sessionId, fileName)
        Log.i(TAG, "Deleted file '$fileName' and its hash from session '$sessionId'")
    }

    fun clearSession(sessionId: String) {
        store.clearSession(sessionId)
    }

    fun clearAllDocuments() {
        store.clearAll()
    }

    private fun calculateFileHash(file: File): String? {
        return try {
            val digest = MessageDigest.getInstance("SHA-256")
            file.inputStream().use { input ->
                val buffer = ByteArray(8192)
                var bytesRead: Int
                while (input.read(buffer).also { bytesRead = it } != -1) {
                    digest.update(buffer, 0, bytesRead)
                }
            }
            digest.digest().joinToString("") { "%02x".format(it) }
        } catch (e: Throwable) {
            Log.e(TAG, "Hash calculation failed: ${e.message ?: e.javaClass.simpleName}")
            null
        }
    }
}
