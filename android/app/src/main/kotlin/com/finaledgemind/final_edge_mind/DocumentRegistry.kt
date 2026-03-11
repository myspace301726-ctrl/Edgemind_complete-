package com.finaledgemind.final_edge_mind

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.util.Log

data class DocumentRecord(
    val docId: String,
    val fileName: String,
    val filePath: String,
    val fileHash: String,
    val lastIndexedAt: Long,
    val chunkCount: Int,
    val status: String
)

class DocumentRegistry(context: Context) : SQLiteOpenHelper(context, "em_registry.db", null, 1) {

    companion object {
        private const val TAG = "DocumentRegistry"
        private const val TABLE = "documents"
        
        const val STATUS_INDEXED = "INDEXED"
        const val STATUS_PENDING = "PENDING"
        const val STATUS_DELETED = "DELETED"
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("""
            CREATE TABLE IF NOT EXISTS $TABLE (
                doc_id TEXT PRIMARY KEY,
                file_name TEXT NOT NULL,
                file_path TEXT NOT NULL,
                file_hash TEXT NOT NULL,
                last_indexed_at INTEGER NOT NULL,
                chunk_count INTEGER NOT NULL,
                status TEXT NOT NULL
            )
        """)
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        db.execSQL("DROP TABLE IF EXISTS $TABLE")
        onCreate(db)
    }

    fun init() {
        writableDatabase
        Log.i(TAG, "DocumentRegistry initialized")
    }

    fun upsertDocument(doc: DocumentRecord) {
        val cv = ContentValues().apply {
            put("doc_id", doc.docId)
            put("file_name", doc.fileName)
            put("file_path", doc.filePath)
            put("file_hash", doc.fileHash)
            put("last_indexed_at", doc.lastIndexedAt)
            put("chunk_count", doc.chunkCount)
            put("status", doc.status)
        }
        writableDatabase.insertWithOnConflict(
            TABLE, null, cv, SQLiteDatabase.CONFLICT_REPLACE
        )
    }

    fun getDocumentByPath(path: String): DocumentRecord? {
        val cursor = readableDatabase.rawQuery("SELECT * FROM $TABLE WHERE file_path = ?", arrayOf(path))
        return cursor.use {
            if (it.moveToFirst()) {
                DocumentRecord(
                    docId = it.getString(0),
                    fileName = it.getString(1),
                    filePath = it.getString(2),
                    fileHash = it.getString(3),
                    lastIndexedAt = it.getLong(4),
                    chunkCount = it.getInt(5),
                    status = it.getString(6)
                )
            } else null
        }
    }

    fun markAsDeleted(path: String) {
        val cv = ContentValues().apply { put("status", STATUS_DELETED) }
        writableDatabase.update(TABLE, cv, "file_path = ?", arrayOf(path))
    }
    
    fun getAllIndexedDocuments(): List<DocumentRecord> {
        val cursor = readableDatabase.rawQuery("SELECT * FROM $TABLE WHERE status = ?", arrayOf(STATUS_INDEXED))
        val docs = mutableListOf<DocumentRecord>()
        cursor.use {
            while (it.moveToNext()) {
                docs.add(
                    DocumentRecord(
                        docId = it.getString(0),
                        fileName = it.getString(1),
                        filePath = it.getString(2),
                        fileHash = it.getString(3),
                        lastIndexedAt = it.getLong(4),
                        chunkCount = it.getInt(5),
                        status = it.getString(6)
                    )
                )
            }
        }
        return docs
    }
    
    fun deleteDocumentRecord(docId: String) {
        writableDatabase.delete(TABLE, "doc_id = ?", arrayOf(docId))
    }
}
