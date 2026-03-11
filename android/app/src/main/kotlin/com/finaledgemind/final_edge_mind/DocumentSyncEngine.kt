package com.finaledgemind.final_edge_mind

import android.content.Context
import android.util.Log
import com.finaledgemind.final_edge_mind.core.engines.VectorStore
import java.io.File
import java.security.MessageDigest
import java.util.UUID

class DocumentSyncEngine(
    private val context: Context,
    private val registry: DocumentRegistry,
    private val vectorStore: VectorStore
) {
    companion object {
        private const val TAG = "DocSyncEngine"
    }

    /**
     * Scans a target directory, compares files against the SQLite registry,
     * and performs the diff logic (NEW, MODIFIED, UNCHANGED, DELETED).
     */
    fun syncDirectory(directory: File) {
        if (!directory.exists() || !directory.isDirectory) {
            Log.e(TAG, "Sync targeting invalid directory: ${directory.absolutePath}")
            return
        }

        Log.i(TAG, "Starting sync for directory: ${directory.absolutePath}")
        
        val currentFilesOnDisk = directory.listFiles() ?: emptyArray()
        val currentPathsOnDisk = currentFilesOnDisk.map { it.absolutePath }
        
        // 1. Check for NEW, MODIFIED, or UNCHANGED files
        for (file in currentFilesOnDisk) {
            if (file.isDirectory) continue // Skip nested for now
            
            val currentHash = calculateMD5(file)
            val existingRecord = registry.getDocumentByPath(file.absolutePath)
            
            if (existingRecord == null) {
                // Completely NEW file
                Log.i(TAG, "NEW File detected: ${file.name}")
                processAndIndexFile(file, currentHash)
            } else if (existingRecord.fileHash != currentHash) {
                // MODIFIED file
                Log.i(TAG, "MODIFIED File detected: ${file.name}. Hash changed.")
                // Remove old chunks from vector store first
                vectorStore.clearSession(existingRecord.docId) // docId acts as session_id
                processAndIndexFile(file, currentHash, existingRecord.docId)
            } else {
                // UNCHANGED
                Log.d(TAG, "UNCHANGED File skipped: ${file.name}")
            }
        }
        
        // 2. Check for DELETED files (Exists in DB, but not on Disk)
        val allIndexedDocs = registry.getAllIndexedDocuments()
        for (doc in allIndexedDocs) {
            if (!currentPathsOnDisk.contains(doc.filePath)) {
                Log.i(TAG, "DELETED File detected (missing from disk): ${doc.fileName}")
                // Remove chunks from vector store
                vectorStore.clearSession(doc.docId)
                // Mark deleted in registry
                registry.deleteDocumentRecord(doc.docId)
            }
        }
        
        Log.i(TAG, "Sync complete.")
    }

    private fun processAndIndexFile(file: File, fileHash: String, existingDocId: String? = null) {
        val docId = existingDocId ?: UUID.randomUUID().toString()
        
        // Mark as pending
        registry.upsertDocument(DocumentRecord(
            docId = docId,
            fileName = file.name,
            filePath = file.absolutePath,
            fileHash = fileHash,
            lastIndexedAt = System.currentTimeMillis(),
            chunkCount = 0,
            status = DocumentRegistry.STATUS_PENDING
        ))
        
        try {
            // TODO: In the next step, we will call Semantic Chunking -> Embeddings -> VectorStore
            val content = file.readText()
            Log.i(TAG, "Read ${content.length} characters from ${file.name}. Ready for chunking.")
            
            // Mock chunk count for now until we implement the chunker
            val mockChunkCount = 1 
            
            registry.upsertDocument(DocumentRecord(
                docId = docId,
                fileName = file.name,
                filePath = file.absolutePath,
                fileHash = fileHash,
                lastIndexedAt = System.currentTimeMillis(),
                chunkCount = mockChunkCount,
                status = DocumentRegistry.STATUS_INDEXED
            ))
            
            Log.i(TAG, "Successfully indexed: ${file.name}")
            
        } catch (e: Exception) {
            Log.e(TAG, "Failed to read/process file: ${file.name}", e)
        }
    }

    private fun calculateMD5(file: File): String {
        val digest = MessageDigest.getInstance("MD5")
        file.inputStream().use { 
            val buffer = ByteArray(8192)
            var read: Int
            while (it.read(buffer).also { read = it } != -1) {
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }
}
