package com.finaledgemind.final_edge_mind.core.engines

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.content.ContentValues
import android.app.ActivityManager
import android.util.Log
import kotlin.math.sqrt

data class VectorChunk(
    val id: Long,
    val sessionId: String,
    val content: String,
    val embedding: FloatArray? = null,
    var score: Float = 0f
)

/**
 * SQLite-backed vector store for offline RAG.
 * Stores text chunks + their float embeddings.
 * Top-K retrieval uses cosine similarity in Kotlin.
 */
class VectorStore(private val context: Context) : SQLiteOpenHelper(context, "em_vectors.db", null, 3) {

    companion object {
        private const val TAG = "VectorStore"
        private const val TABLE_VECTORS = "chunk_vectors"
        private const val TABLE_FTS = "chunk_fts"
        private const val TABLE_HASHES = "file_hashes"
        private const val RRF_K = 60f // Standard constant for RRF
        const val GLOBAL_RAG_SESSION_ID = "_global_rag_folder_"
    }

    override fun onCreate(db: SQLiteDatabase) {
        // Table 1: Dense Vectors
        db.execSQL("""
            CREATE TABLE IF NOT EXISTS $TABLE_VECTORS (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                session_id TEXT NOT NULL,
                content TEXT NOT NULL,
                embedding BLOB NOT NULL
            )
        """)
        
        // Table 2: Sparse FTS5 (BM25)
        try {
            db.execSQL("""
                CREATE VIRTUAL TABLE IF NOT EXISTS $TABLE_FTS USING fts5(
                    content,
                    session_id UNINDEXED,
                    vector_id UNINDEXED
                )
            """)
        } catch (e: Exception) {
            Log.w(TAG, "Device does not support SQLite FTS5. Sparse search disabled. (${e.message})")
        }

        // Table 3: File hash tracking for deduplication
        db.execSQL("""
            CREATE TABLE IF NOT EXISTS $TABLE_HASHES (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                session_id TEXT NOT NULL,
                file_name TEXT NOT NULL,
                file_hash TEXT NOT NULL,
                chunk_count INTEGER DEFAULT 0,
                indexed_at INTEGER DEFAULT 0
            )
        """)

        // Index for faster session-scoped queries
        db.execSQL("CREATE INDEX IF NOT EXISTS idx_vectors_session ON $TABLE_VECTORS(session_id)")
        db.execSQL("CREATE INDEX IF NOT EXISTS idx_hashes_session ON $TABLE_HASHES(session_id, file_name)")
    }

    override fun onUpgrade(db: SQLiteDatabase, old: Int, new: Int) {
        if (old < 3) {
            // Migrate: add hash table and index without dropping existing data
            db.execSQL("""
                CREATE TABLE IF NOT EXISTS $TABLE_HASHES (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    session_id TEXT NOT NULL,
                    file_name TEXT NOT NULL,
                    file_hash TEXT NOT NULL,
                    chunk_count INTEGER DEFAULT 0,
                    indexed_at INTEGER DEFAULT 0
                )
            """)
            db.execSQL("CREATE INDEX IF NOT EXISTS idx_vectors_session ON $TABLE_VECTORS(session_id)")
            db.execSQL("CREATE INDEX IF NOT EXISTS idx_hashes_session ON $TABLE_HASHES(session_id, file_name)")
            Log.i(TAG, "Migrated DB to version 3: added file_hashes table + indexes")
        }
    }

    fun init() {
        writableDatabase // trigger onCreate
        // Lazy fallback for existing databases where FTS5 failed to create the table
        try {
            writableDatabase.execSQL("""
                CREATE VIRTUAL TABLE IF NOT EXISTS $TABLE_FTS USING fts4(
                    content,
                    session_id,
                    vector_id
                )
            """)
        } catch (e: Exception) {
            Log.w(TAG, "Could not lazily initialize FTS4 table: ${e.message}")
        }
        Log.i(TAG, "VectorStore initialized")
    }

    // ── Hash-based Dedup ─────────────────────────────────────────────

    /** Check if a file with the given hash is already indexed */
    fun getStoredHash(sessionId: String, fileName: String): String? {
        return try {
            val cursor = readableDatabase.rawQuery(
                "SELECT file_hash FROM $TABLE_HASHES WHERE session_id = ? AND file_name = ?",
                arrayOf(sessionId, fileName)
            )
            cursor.use {
                if (it.moveToFirst()) it.getString(0) else null
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error getting hash: ${e.message}")
            null
        }
    }

    /** Register a file hash after successful indexing */
    fun registerFileHash(sessionId: String, fileName: String, hash: String, chunkCount: Int) {
        // Remove old entry if exists
        writableDatabase.delete(TABLE_HASHES, "session_id = ? AND file_name = ?", arrayOf(sessionId, fileName))
        val cv = ContentValues().apply {
            put("session_id", sessionId)
            put("file_name", fileName)
            put("file_hash", hash)
            put("chunk_count", chunkCount)
            put("indexed_at", System.currentTimeMillis())
        }
        writableDatabase.insert(TABLE_HASHES, null, cv)
    }

    /** Remove hash entry for a file */
    fun removeFileHash(sessionId: String, fileName: String) {
        writableDatabase.delete(TABLE_HASHES, "session_id = ? AND file_name = ?", arrayOf(sessionId, fileName))
    }

    fun insert(sessionId: String, content: String, embedding: FloatArray): Long {
        val blob = floatArrayToBlob(embedding)
        Log.d(TAG, "Inserting vector for session $sessionId (Size: ${embedding.size})")
        val cvVectors = ContentValues().apply {
            put("session_id", sessionId)
            put("content", content)
            put("embedding", blob)
        }
        val id = writableDatabase.insert(TABLE_VECTORS, null, cvVectors)
        
        try {
            val cvFts = ContentValues().apply {
                put("content", content)
                put("session_id", sessionId)
                put("vector_id", id)
            }
            writableDatabase.insert(TABLE_FTS, null, cvFts)
        } catch (e: Exception) {
            // Ignore if FTS5 is not supported on this device
            Log.d(TAG, "Skipped FTS index for chunk $id")
        }
        return id
    }

    /** Return top-K chunks by hybrid search (Dense Cosine + Sparse BM25 + RRF). */
    fun query(queryStr: String, queryVector: FloatArray, topK: Int, targetSessionId: String? = null): List<VectorChunk> {
        val sId = targetSessionId ?: GLOBAL_RAG_SESSION_ID
        
        // 8️⃣ Memory Guard: Reduce topK if device is low on RAM
        var dynamicTopK = topK
        try {
            val am = context.getSystemService(Context.ACTIVITY_SERVICE) as? android.app.ActivityManager
            val mi = android.app.ActivityManager.MemoryInfo()
            am?.getMemoryInfo(mi)
            
            if (mi.lowMemory || mi.availMem < 150 * 1024 * 1024) { // 150MB Threshold
                Log.w(TAG, "Low memory detected (${mi.availMem / 1024 / 1024}MB). Capping retrieval.")
                dynamicTopK = if (mi.lowMemory) minOf(topK, 3) else minOf(topK, 10)
            }
        } catch (e: Exception) { 
            Log.e(TAG, "Memory check failed: ${e.message}")
        }

        val denseResults = queryDense(queryStr, queryVector, sId)
        val sparseResults = querySparse(queryStr, sId)
        return applyRRF(denseResults, sparseResults, dynamicTopK)
    }

    private fun queryDense(queryStr: String, queryVector: FloatArray, targetSessionId: String): List<VectorChunk> {
        // O7: Pre-filter with FTS to reduce cosine similarity computations
        val candidateIds = getFtsPreFilterIds(queryStr, targetSessionId, 100)
        
        val query = if (candidateIds != null && candidateIds.isNotEmpty()) {
            val idList = candidateIds.joinToString(",")
            "SELECT id, embedding FROM $TABLE_VECTORS WHERE session_id = ? AND id IN ($idList)"
        } else {
            "SELECT id, embedding FROM $TABLE_VECTORS WHERE session_id = ?"
        }
        
        val scores = mutableListOf<Pair<Long, Float>>()
        val cursor = readableDatabase.rawQuery(query, arrayOf(targetSessionId))
        try {
            cursor.use {
                while (it.moveToNext()) {
                    val id = it.getLong(0)
                    val emb = blobToFloatArray(it.getBlob(1))
                    scores.add(id to cosineSimilarity(queryVector, emb))
                }
            }
        } catch (e: Throwable) {
            Log.e(TAG, "queryDense cursor OOM/error: ${e.javaClass.simpleName}: ${e.message}")
            return emptyList()
        }
        
        // Take top 50 candidates by score to fetch full content (prevents OOM)
        val topCandidates = scores.sortedByDescending { it.second }.take(50)
        if (topCandidates.isEmpty()) return emptyList()

        val results = mutableListOf<VectorChunk>()
        val idsToFetch = topCandidates.joinToString(",") { it.first.toString() }
        val contentQuery = "SELECT id, session_id, content FROM $TABLE_VECTORS WHERE id IN ($idsToFetch)"
        val contentCursor = readableDatabase.rawQuery(contentQuery, null)
        
        contentCursor.use {
            while (it.moveToNext()) {
                val id = it.getLong(0)
                val sid = it.getString(1)
                val content = it.getString(2)
                val score = topCandidates.find { it.first == id }?.second ?: 0f
                results.add(VectorChunk(id, sid, content, score = score))
            }
        }

        return results.sortedByDescending { it.score }
    }

    /** O7: Get candidate chunk IDs from FTS for pre-filtering dense search */
    private fun getFtsPreFilterIds(queryStr: String, sessionId: String, limit: Int): List<Long>? {
        // Disabled: Pre-filtering by FTS restricts dense semantic search to exact keyword matches.
        // We must return null to trigger a full semantic table scan for high recall RAG.
        return null
    }

    private fun querySparse(queryStr: String, targetSessionId: String): List<VectorChunk> {
        // FTS5 BM25 search
        val safeQuery = queryStr.replace(Regex("[^a-zA-Z0-9 ]"), "").trim()
        if (safeQuery.isBlank()) return emptyList()
        val ftsQuery = safeQuery.split(" ").joinToString(" OR ") { "$it*" }
        
        try {
            // Android Support: Removed bm25() and ORDER BY score to support older Android SQLite instances.
            // Items are returned in default FTS MATCH order. The RRF algorithm handles merging.
            val query = """
                SELECT vector_id, session_id, content
                FROM $TABLE_FTS 
                WHERE $TABLE_FTS MATCH ? 
                AND session_id = ?
                LIMIT 50
            """.trimIndent()

            val cursor = readableDatabase.rawQuery(query, arrayOf(ftsQuery, targetSessionId))
            val results = mutableListOf<VectorChunk>()
            
            cursor.use {
                while (it.moveToNext()) {
                    val id = it.getLong(0)
                    val sid = it.getString(1)
                    val content = it.getString(2)
                    // FTS5 bm25 not reliably supported, use arbitrary score. RRF relies on list index.
                    val score = 1.0f 
                    results.add(VectorChunk(id, sid, content, score = score))
                }
            }
            return results
        } catch (e: Exception) {
            Log.w(TAG, "Sparse search failed (fallback to dense-only): ${e.message}")
            return emptyList()
        }
    }

    private fun applyRRF(dense: List<VectorChunk>, sparse: List<VectorChunk>, topK: Int): List<VectorChunk> {
        val rrfScores = mutableMapOf<Long, Float>()
        val chunkMap = mutableMapOf<Long, VectorChunk>()

        // 1. Process Dense Ranks
        dense.forEachIndexed { rank, chunk ->
            chunkMap[chunk.id] = chunk
            val currentScore = rrfScores.getOrDefault(chunk.id, 0f)
            rrfScores[chunk.id] = currentScore + (1.0f / (RRF_K + rank + 1))
        }

        // 2. Process Sparse Ranks
        sparse.forEachIndexed { rank, chunk ->
            if (!chunkMap.containsKey(chunk.id)) chunkMap[chunk.id] = chunk
            val currentScore = rrfScores.getOrDefault(chunk.id, 0f)
            rrfScores[chunk.id] = currentScore + (1.0f / (RRF_K + rank + 1))
        }

        // 3. Sort by RRF score and return
        return rrfScores.entries
            .map { chunkMap[it.key]!!.apply { score = it.value } }
            .sortedByDescending { it.score }
            .take(topK)
    }



    /** Returns a list of distinct filenames indexed in the given session */
    fun getIndexedFiles(sessionId: String): List<String> {
        val files = mutableListOf<String>()
        try {
            // Log available memory for OOM diagnosis
            val rt = Runtime.getRuntime()
            val freeMB = (rt.freeMemory() + (rt.maxMemory() - rt.totalMemory())) / (1024 * 1024)
            Log.d(TAG, "getIndexedFiles: Available heap ~${freeMB}MB, session=$sessionId")

            val cursor = readableDatabase.rawQuery(
                "SELECT file_name FROM $TABLE_HASHES WHERE session_id = ? ORDER BY indexed_at DESC",
                arrayOf(sessionId)
            )
            cursor.use {
                while (it.moveToNext()) {
                    files.add(it.getString(0))
                }
            }
            Log.d(TAG, "getIndexedFiles: Found ${files.size} files")
        } catch (e: Throwable) {
            Log.e(TAG, "Error getting indexed files (OOM or DB error): ${e.javaClass.simpleName}: ${e.message}")
        }
        return files
    }

    /** Deletes all chunks for a specific file in a session */
    fun deleteFileByName(sessionId: String, fileName: String) {
        try {
            val pattern = "[Source: $fileName]%"
            val deleted = writableDatabase.delete(
                TABLE_VECTORS,
                "session_id = ? AND content LIKE ?",
                arrayOf(sessionId, pattern)
            )
            try {
                writableDatabase.delete(
                    TABLE_FTS,
                    "session_id = ? AND content LIKE ?",
                    arrayOf(sessionId, pattern)
                )
            } catch (e: Exception) { /* FTS table might be missing. Ignore. */ }
            Log.i(TAG, "Deleted $deleted chunks for file '$fileName' in session '$sessionId'")
        } catch (e: Exception) {
            Log.e(TAG, "Error deleting file '$fileName': ${e.message}")
        }
    }

    /** Clears all data for a specific session (vectors, FTS, and file hashes) */
    fun clearSession(sessionId: String) {
        try {
            val vecDel = writableDatabase.delete(TABLE_VECTORS, "session_id = ?", arrayOf(sessionId))
            val ftsDel = try { writableDatabase.delete(TABLE_FTS, "session_id = ?", arrayOf(sessionId)) } catch (e: Exception) { 0 }
            val hashDel = writableDatabase.delete(TABLE_HASHES, "session_id = ?", arrayOf(sessionId))
            Log.i(TAG, "clearSession($sessionId): Deleted $vecDel vectors, $ftsDel FTS, $hashDel hashes")
        } catch (e: Throwable) {
            Log.e(TAG, "clearSession error: ${e.javaClass.simpleName}: ${e.message}")
        }
    }

    fun clearAll() {
        try {
            Log.i(TAG, "clearAll() triggered. Attempting to delete all rows from SQLite...")
            val vecRows = writableDatabase.delete(TABLE_VECTORS, null, null)
            val ftsRows = try { writableDatabase.delete(TABLE_FTS, null, null) } catch (e: Exception) { 0 }
            val hashRows = writableDatabase.delete(TABLE_HASHES, null, null)
            Log.i(TAG, "clearAll() SUCCESS: Deleted $vecRows vectors, $ftsRows FTS entries, $hashRows file hashes.")
        } catch (e: Exception) {
            Log.e(TAG, "CRITICAL ERROR in clearAll(): ${e.message}", e)
            throw e
        }
    }

    // ── Utility ──────────────────────────────────────────────────────────

    private fun cosineSimilarity(a: FloatArray, b: FloatArray): Float {
        if (a.size != b.size) return 0f
        var dot = 0f; var normA = 0f; var normB = 0f
        for (i in a.indices) {
            dot  += a[i] * b[i]
            normA += a[i] * a[i]
            normB += b[i] * b[i]
        }
        val denom = sqrt(normA) * sqrt(normB)
        return if (denom == 0f) 0f else dot / denom
    }

    private fun floatArrayToBlob(arr: FloatArray): ByteArray {
        val buf = java.nio.ByteBuffer.allocate(arr.size * 4)
        arr.forEach { buf.putFloat(it) }
        return buf.array()
    }

    private fun blobToFloatArray(blob: ByteArray): FloatArray {
        val buf = java.nio.ByteBuffer.wrap(blob)
        return FloatArray(blob.size / 4) { buf.getFloat() }
    }
}
