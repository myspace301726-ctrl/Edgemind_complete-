package com.finaledgemind.final_edge_mind.tools

import android.content.Context
import com.finaledgemind.final_edge_mind.domain.services.RagService
import org.json.JSONObject

class ToolRegistry(private val context: Context, private val ragService: RagService) {
    
    private val tools = mutableMapOf<String, AgentTool>()
    private var promptConfig: org.json.JSONObject = org.json.JSONObject()

    init {
        register(AlarmTool(context))
        register(CalendarTool(context))
        register(ContactsTool(context))
        register(SmsTool(context))
        register(EmailTool(context))
        register(WhatsAppTool(context))
        register(TorchTool(context))
        register(SearchDocumentsTool(ragService))
        register(MusicTool(context))
        register(NotesTool(context))
    }

    fun setPromptConfig(config: org.json.JSONObject) {
        this.promptConfig = config
    }

    private fun register(tool: AgentTool) {
        tools[tool.name] = tool
    }

    /**
     * Generates the system prompt injection that tells the LLM 
     * exactly what tools it has available and how to ask to use them.
     */
    fun getToolDefinitionsPrompt(): String {
        return buildToolPrompt(tools.values.toList())
    }

    /**
     * O9: Returns a compressed tool prompt containing only tools relevant to the query.
     * Reduces prompt tokens from ~500 to ~100 for targeted queries.
     */
    fun getRelevantToolsPrompt(query: String): String {
        val lowerQuery = query.lowercase()
        
        // Keyword → tool name mapping
        val keywordMap = mapOf(
            "alarm" to listOf("set_alarm"),
            "wake" to listOf("set_alarm"),
            "remind" to listOf("set_alarm", "add_calendar_event"),
            "timer" to listOf("set_alarm"),
            "calendar" to listOf("add_calendar_event"),
            "event" to listOf("add_calendar_event"),
            "meeting" to listOf("add_calendar_event"),
            "schedule" to listOf("add_calendar_event"),
            "sms" to listOf("send_sms", "search_contacts"),
            "text" to listOf("send_sms", "search_contacts"),
            "message" to listOf("send_sms", "send_whatsapp", "search_contacts"),
        "send" to listOf("send_sms", "send_whatsapp", "send_email", "search_contacts"),
            "contact" to listOf("search_contacts"),
            "phone" to listOf("search_contacts"),
            "flashlight" to listOf("toggle_torch"),
            "torch" to listOf("toggle_torch"),
            "light" to listOf("toggle_torch"),
            "turn on" to listOf("toggle_torch"),
            "email" to listOf("send_email", "search_contacts"),
            "mail" to listOf("send_email", "search_contacts"),
            "whatsapp" to listOf("send_whatsapp", "search_contacts"),
            "search" to listOf("search_documents"),
            "find" to listOf("search_documents", "search_contacts"),
            "document" to listOf("search_documents"),
            "song" to listOf("play_music"),
            "music" to listOf("play_music"),
            "play" to listOf("play_music"),
            "spotify" to listOf("play_music"),
            "youtube" to listOf("play_music"),
            "note" to listOf("create_note"),
            "save" to listOf("create_note"),
            "remember" to listOf("create_note"),
            "write down" to listOf("create_note"),
            "jot" to listOf("create_note"),
        )

        val matchedToolNames = mutableSetOf<String>()
        keywordMap.forEach { (keyword, toolNames) ->
            if (lowerQuery.contains(keyword)) {
                matchedToolNames.addAll(toolNames)
            }
        }

        val relevantTools = if (matchedToolNames.isNotEmpty()) {
            tools.values.filter { it.name in matchedToolNames }
        } else {
            tools.values.toList() // No match → send all tools
        }

        return buildToolPrompt(relevantTools)
    }

    private fun buildToolPrompt(toolList: List<AgentTool>): String {
        val toolObj = promptConfig.optJSONObject("tool_instructions") ?: org.json.JSONObject()
        val header = toolObj.optString("header", "You have access to the following tools:\n\n")
        val itemTemplate = toolObj.optString("tool_item", "Tool Name: {name}\nDescription: {description}\nParameters Schema: {schema}\n\n")
        val footer = toolObj.optString("footer", "To use a tool, you MUST output a raw JSON object...") // (shortened for clarity)

        val sysPrompt = StringBuilder()
        sysPrompt.append(header)
        
        toolList.forEach { tool ->
            var item = itemTemplate.replace("{name}", tool.name)
            item = item.replace("{description}", tool.description)
            item = item.replace("{schema}", tool.parameterSchema)
            sysPrompt.append(item)
        }

        sysPrompt.append(footer)
        return sysPrompt.toString()
    }

    /**
     * Executes a tool requested by the LLM.
     * @param toolCallJson The strict JSON string outputted by the LLM
     */
    suspend fun executeTool(toolCallJson: String, currentSessionId: String? = null): String {
        return try {
            var parsed = false
            var element: JSONObject? = null
            var testJson = toolCallJson
            for (i in 0..3) {
                try {
                    element = JSONObject(testJson)
                    parsed = true
                    break
                } catch (e: Exception) {
                    testJson += "}"
                }
            }
            if (!parsed || element == null) {
                return "System Error: Failed to parse tool call JSON. Please correct your formatting and try again."
            }
            
            // Flexible field extraction: accept multiple field names for the tool action
            var actionName = element.optString("action", "").ifEmpty {
                element.optString("tool_name", "").ifEmpty {
                    element.optString("name", "").ifEmpty {
                        element.optString("tool", "")
                    }
                }
            }
            val params = element.optJSONObject("parameters") 
                ?: element.optJSONObject("params") 
                ?: element

            if (actionName.isEmpty()) {
                if (params.has("content") || params.has("title")) {
                    // DISAMBIGUATION: If it has 'content', it's almost certainly a Note.
                    // Calendar uses 'description' and 'title'.
                    actionName = if (params.has("content")) "create_note" else "add_calendar_event"
                }
                else if (params.has("hour") || params.has("minute") || params.has("label")) actionName = "set_alarm"
                else if (params.has("query")) actionName = "search_documents"
                else if (params.has("to_email") || params.has("to")) actionName = "send_email"
                else if (params.has("phone_number") && params.has("message") && params.optString("message_type") == "whatsapp") actionName = "send_whatsapp"
                else if (params.has("phone_number") && params.has("message")) actionName = "send_sms"
                else if (params.has("song")) actionName = "play_music"
                else if (params.has("name")) actionName = "search_contacts"
                else if (params.has("state")) actionName = "toggle_torch"
            }

            if (actionName.isEmpty()) {
                return "System Error: Could not find action name or guess tool from parameters. Please output an exact 'action' field."
            }

            val tool = tools[actionName]
            if (tool == null) {
                return "Observation Error: Tool '$actionName' does not exist."
            }

            // Inject current session ID into params 
            if (currentSessionId != null) {
                params.put("_session_id", currentSessionId)
            }

            // Fix common parameter name variations for robustness
            if (actionName == "send_email" && params.has("to") && !params.has("to_email")) {
                params.put("to_email", params.getString("to"))
            }

            // Execute the tool and return the observation string back to the LLM
            val result = tool.execute(params)
            "Observation from $actionName: $result"

        } catch (e: Exception) {
            "System Error: Failed to parse tool call JSON: ${e.message}"
        }
    }
}
