package com.finaledgemind.final_edge_mind.domain.services

import android.util.Log
import com.finaledgemind.final_edge_mind.core.engines.LlmEngine
import com.finaledgemind.final_edge_mind.tools.ToolRegistry
import com.google.ai.edge.litertlm.Content
import org.json.JSONObject

class AgentService(
    private val llmEngine: LlmEngine,
    private val toolRegistry: ToolRegistry
) {
    private val MAX_REACT_STEPS = 5
    private var promptConfig: JSONObject = JSONObject()

    fun setPromptConfig(config: JSONObject) {
        this.promptConfig = config
        toolRegistry.setPromptConfig(config)
    }

    private fun getPrompt(category: String, key: String, default: String): String {
        return try {
            promptConfig.optJSONObject(category)?.optString(key, default) ?: default
        } catch (e: Exception) { default }
    }

    private fun extractJson(text: String): String {
        val startIndex = text.indexOf('{')
        if (startIndex == -1) return ""
        
        // Find the LAST closing brace to ensure we capture nested objects
        var endIndex = text.lastIndexOf('}')
        var jsonStr = if (endIndex > startIndex) {
            text.substring(startIndex, endIndex + 1)
        } else {
            // Truncated JSON without a closing brace. Try to auto-close.
            text.substring(startIndex) + "\n  }\n}"
        }
        return jsonStr
    }

    suspend fun generateReAct(
        systemPrompt: String,
        messages: List<Map<String, String>>,
        onToken: (String) -> Unit
    ) {
        if (!llmEngine.isModelLoaded) {
            onToken("\n[System Error: AI Engine is not initialized! Import a .litertlm model in Settings.]\n")
            return
        }

        val sessionKey = "tool_session"
        val cleanSystemPrompt = systemPrompt.replace("[TOOL_MODE]", "").trim()

        try {
            val lastUserMsg = messages.lastOrNull { it["role"] == "user" }?.get("content") ?: ""
            val fullSystemPrompt = "$cleanSystemPrompt\n\n${toolRegistry.getRelevantToolsPrompt(lastUserMsg)}"
            
            val conv = llmEngine.getOrCreateConversation(sessionKey, fullSystemPrompt, 0.7f)
            
            val contentParts = mutableListOf<Content>(Content.Text(lastUserMsg))
            
            var step = 0
            var finalAnswerReached = false

            // Initially send invisible tokens while letting the loop capture the string response
            var response = llmEngine.sendMessageStreaming(conv, contentParts, interceptToken = { token -> onToken(token) })

            while (step < MAX_REACT_STEPS && !finalAnswerReached) {
                step++
                Log.d("AgentService", "[Tool Mode] Step $step LLM Response:\n$response")
                val jsonString = extractJson(response)
                val looksLikeToolCall = jsonString.length > 5 && jsonString.startsWith("{")
                Log.d("AgentService", "[Tool Mode] Extracted JSON: '$jsonString'. looksLikeToolCall=$looksLikeToolCall")

                if (looksLikeToolCall) {
                    onToken("__CLEAR_TEXT__")
                    val executingToken = getPrompt("react_instructions", "executing_token", "\n⚙️ Executing action...\n")
                    onToken(executingToken)
                    
                    val observation = toolRegistry.executeTool(jsonString)
                    
                    val obsPrefix = getPrompt("react_instructions", "observation_prefix", "✅ ")
                    onToken("$obsPrefix $observation\n")
                    
                    val followUpTemplate = getPrompt("react_instructions", "follow_up_template", "Tool result: {observation}\nPlease provide a brief final response to the user.")
                    val followUpText = followUpTemplate.replace("{observation}", observation)
                    
                    val followUp = mutableListOf<Content>(Content.Text(followUpText))
                    
                    response = llmEngine.sendMessageStreaming(conv, followUp) { token -> 
                        onToken(token) 
                    }
                } else {
                    finalAnswerReached = true
                }
            }
        } catch (e: Exception) {
            Log.e("AgentService", "Error in ReAct loop", e)
            onToken("\n[System Error: ${e.message}]\n")
            llmEngine.closeSession(sessionKey)
        }
    }
}
