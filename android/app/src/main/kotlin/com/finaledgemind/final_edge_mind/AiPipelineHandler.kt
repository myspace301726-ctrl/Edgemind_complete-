package com.finaledgemind.final_edge_mind

import android.content.Context
import android.util.Log
import kotlinx.coroutines.*
import org.json.JSONObject

import com.finaledgemind.final_edge_mind.core.engines.*
import com.finaledgemind.final_edge_mind.domain.services.*
import com.finaledgemind.final_edge_mind.tools.ToolRegistry

class AiPipelineHandler(private val context: Context, private val onToken: (String) -> Unit) {
    private val scope = CoroutineScope(Dispatchers.Default)

    // Core Engines
    private val ocrEngine by lazy { OcrEngine(context) }
    private val documentParser by lazy { DocumentParser(context, ocrEngine) }
    private val embeddingEngine by lazy { EmbeddingEngine(context) }
    private val vectorStore by lazy { VectorStore(context) }
    private val semanticChunker by lazy { SemanticChunker() }
    val llmEngine by lazy { LlmEngine(context, onToken) }

    // Business Services
    private val ragService by lazy { RagService(documentParser, semanticChunker, embeddingEngine, vectorStore) }
    private val toolRegistry by lazy { ToolRegistry(context, ragService) }
    private val agentService by lazy { AgentService(llmEngine, toolRegistry) }
    private val chatService by lazy { ChatService(llmEngine) }
    
    val search by lazy { OnlineSearchHandler(context) }
    val stt by lazy { OfflineSttEngine(context) }
    val tts by lazy { OfflineTtsEngine(context) }

    private var isReady = false

    fun initialize(config: String, onDone: (Boolean) -> Unit) {
        scope.launch {
            try { vectorStore.init() } catch(e: Exception){}
            
            var promptConfig: JSONObject? = null
            try {
                promptConfig = JSONObject(config)
                agentService.setPromptConfig(promptConfig)
                chatService.setPromptConfig(promptConfig)
            } catch (e: Exception) { Log.e("AiPipeline", "Failed to parse config") }

            llmEngine.ensureInitialized(promptConfig)
            tts.init()
            isReady = true
            onDone(true)
        }
    }

    fun generateResponse(messages: List<Map<String, String>>, imagePath: String?, retrievedContext: List<String>, systemPrompt: String, temperature: Float) {
        scope.launch {
            if (!isReady) return@launch
            
            val isToolMode = systemPrompt.contains("[TOOL_MODE]")
            if (isToolMode) {
                // Agent Loop
                agentService.generateReAct(systemPrompt, messages, onToken)
                onToken("[DONE]")
            } else {
                // Standard Chat / RAG query
                chatService.generateResponse(systemPrompt, messages, retrievedContext, imagePath, temperature, onToken)
                onToken("[DONE]")
            }
        }
    }

    suspend fun extractDocumentText(p: String, m: String): String {
        return ragService.extractTextDirect(p, m, isRagMode = false)
    }

    fun indexDocument(p: String, m: String, targetSessionId: String?, d: (String) -> Unit) {
        scope.launch { 
            try { 
                val status = ragService.indexFile(p, m, targetSessionId, isRagMode = true) 
                d(status) 
            } catch (e: Exception) { 
                Log.e("AiPipeline", "ERROR indexing $p: ${e.message}")
                d("ERROR: ${e.message}") 
            } 
        }
    }

    fun queryDocuments(query: String, topK: Int, targetSessionId: String?, onResult: (List<String>) -> Unit) {
        Log.i("AiPipeline", "queryDocuments called. Query length: ${query.length}, topK: $topK, sessionId: $targetSessionId")
        scope.launch {
            try {
                val results = ragService.query(query, topK, targetSessionId)
                Log.i("AiPipeline", "queryDocuments SUCCESS. Found ${results.size} context chunks.")
                onResult(results)
            } catch (e: Exception) {
                Log.e("AiPipeline", "CRITICAL ERROR in queryDocuments: ${e.message}", e)
                onResult(emptyList())
            }
        }
    }

    fun clearDocuments(onDone: () -> Unit) {
        Log.i("AiPipeline", "clearDocuments called. Executing ragService.clearAllDocuments()...")
        scope.launch {
            try {
                ragService.clearAllDocuments()
                Log.i("AiPipeline", "clearDocuments SUCCESS.")
            } catch (e: Exception) {
                Log.e("AiPipeline", "CRITICAL ERROR in clearDocuments: ${e.message}", e)
            } finally {
                onDone()
            }
        }
    }

    fun clearSessionDocuments(sessionId: String, onDone: () -> Unit) {
        scope.launch {
            try {
                ragService.clearSession(sessionId)
            } catch (e: Exception) {
                Log.e("AiPipeline", "Clear session docs failed: ${e.message}")
            } finally {
                onDone()
            }
        }
    }

    fun getIndexedFiles(sessionId: String): List<String> {
        return try {
            ragService.getIndexedFiles(sessionId)
        } catch (e: Exception) {
            Log.e("AiPipeline", "Get indexed files failed: ${e.message}")
            emptyList()
        }
    }

    fun deleteFileByName(sessionId: String, fileName: String) {
        try {
            ragService.deleteFileByName(sessionId, fileName)
        } catch (e: Exception) {
            Log.e("AiPipeline", "Delete file failed: ${e.message}")
        }
    }

    fun resetCache() = llmEngine.resetCache()
}