package com.finaledgemind.final_edge_mind.tools

import org.json.JSONObject

/**
 * Base interface for all tools the Agent can use.
 */
interface AgentTool {
    /** 
     * The exact name the LLM must use to call this tool. 
     * e.g., "set_alarm", "search_documents"
     */
    val name: String
    
    /** 
     * Detailed description of what the tool does and when the LLM should use it. 
     */
    val description: String
    
    /** 
     * A JSON Schema string defining the required parameters. 
     * Used to prompt the LLM on how to format its output.
     */
    val parameterSchema: String

    /**
     * Executes the tool with the JSON parameters provided by the LLM.
     * Returns a string observation (e.g., "Alarm set successfully for 9:00 AM")
     * which will be fed back into the ReAct loop.
     */
    suspend fun execute(params: JSONObject): String
}
