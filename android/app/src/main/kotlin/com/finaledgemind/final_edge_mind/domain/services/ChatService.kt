package com.finaledgemind.final_edge_mind.domain.services

import android.util.Log
import com.finaledgemind.final_edge_mind.core.engines.LlmEngine
import com.google.ai.edge.litertlm.Content
import org.json.JSONObject

class ChatService(private val llmEngine: LlmEngine) {

    private var promptConfig: JSONObject = JSONObject()

    fun setPromptConfig(config: JSONObject) {
        this.promptConfig = config
    }

    private fun getPrompt(category: String, key: String, default: String): String {
        return try {
            promptConfig.optJSONObject(category)?.optString(key, default) ?: default
        } catch (e: Exception) { default }
    }

    suspend fun generateResponse(
        systemPrompt: String,
        messages: List<Map<String, String>>,
        retrievedContext: List<String>,
        imagePath: String?,
        temperature: Float,
        onToken: (String) -> Unit
    ) {
        if (!llmEngine.isModelLoaded) {
            onToken("\n[System Error: AI Engine is not initialized! Import a .litertlm model in Settings.]\n")
            return
        }

        val sessionKey = "chat_session"

        try {
            // Fix Context Accumulation: If RAG context is injected, it permanently pollutes the LiteRT conversation history.
            // When taking in new RAG context, we must close the old session to flush the old context chunks,
            // and inject ONLY the clean dialogue history into the system prompt to preserve chat continuity.
            var finalSystemPrompt = systemPrompt
            if (retrievedContext.isNotEmpty() && messages.size > 1) {
                llmEngine.closeSession(sessionKey)
                val historyBuilder = java.lang.StringBuilder("\n\n--- Previous Chat History ---\n")
                for (i in 0 until messages.size - 1) {
                    val role = messages[i]["role"]?.capitalize() ?: "User"
                    val content = messages[i]["content"] ?: ""
                    historyBuilder.append("$role: $content\n")
                }
                historyBuilder.append("-----------------------------\n")
                finalSystemPrompt += historyBuilder.toString()
            }

            val conv = llmEngine.getOrCreateConversation(sessionKey, finalSystemPrompt, temperature)

            val lastUserMessage = messages.lastOrNull { it["role"] == "user" }?.get("content") ?: ""

            var textPart = buildString {
                if (retrievedContext.isNotEmpty()) {
                    val header = getPrompt("structural_prompts", "rag_context_header", "Retrieved Documents Context:")
                    val docStart = getPrompt("structural_prompts", "rag_document_start", "--- Document {index} ---")
                    val footer = getPrompt("structural_prompts", "rag_context_end", "--- End of Retrieved Context ---") // 1. Safety Guard: Explicit End Delimiter
                    val questionPrefix = getPrompt("structural_prompts", "rag_user_question_prefix", "User Question: ")

                    Log.i("ChatService", "RAG: Injecting ${retrievedContext.size} context chunks (MaxTokens: 8192)")
                    append(header).append("\n")

                    // 2. Performance Guard: Context Hard Cap (24000 chars ~ 6000 tokens)
                    val maxContextChars = 24000
                    var currentChars = 0
                    var injectedCount = 0

                    for (i in retrievedContext.indices) {
                        val chunk = retrievedContext[i]
                        val chunkTemplate = docStart.replace("{index}", (i + 1).toString()) + "\n" + chunk + "\n\n"
                        
                        if (currentChars + chunkTemplate.length > maxContextChars && injectedCount > 0) {
                            Log.w("ChatService", "RAG: Context Hard Cap reached! Truncating at $injectedCount chunks.")
                            append("[... Additional context truncated for stability ...]\n\n")
                            break
                        }
                        
                        append(chunkTemplate)
                        currentChars += chunkTemplate.length
                        injectedCount++
                    }
                    
                    append(footer).append("\n\n")
                    append(questionPrefix)
                }
                append(lastUserMessage)
            }

            val contentParts = mutableListOf<Content>()
            var hasImage = false

            if (imagePath != null) {
                val imageContent = llmEngine.loadImageContent(imagePath)
                if (imageContent != null) {
                    contentParts.add(imageContent)
                    hasImage = true
                }
            }

            contentParts.add(Content.Text(textPart))

            Log.d("ChatService", "Mode: CHAT | Parts: ${contentParts.size} | HasImage: $hasImage")

            try {
                llmEngine.sendMessageStreaming(conv, contentParts, onToken)
            } catch (imgErr: Throwable) {
                if (hasImage) {
                    Log.w("ChatService", "Image send failed, retrying text-only: ${imgErr.message}")
                    val textOnly = mutableListOf<Content>(Content.Text("[User attached an image]\n$textPart"))
                    // Need fresh conversation if it failed
                    llmEngine.closeSession(sessionKey)
                    val freshConv = llmEngine.getOrCreateConversation(sessionKey, systemPrompt, temperature)
                    llmEngine.sendMessageStreaming(freshConv, textOnly, onToken)
                } else {
                    throw imgErr
                }
            }
        } catch (e: Throwable) {
            Log.e("ChatService", "Error in generation", e)
            onToken("\n[System Error: ${e.message}]\n")
            llmEngine.closeSession(sessionKey) // Reset on error
        }
    }
}
