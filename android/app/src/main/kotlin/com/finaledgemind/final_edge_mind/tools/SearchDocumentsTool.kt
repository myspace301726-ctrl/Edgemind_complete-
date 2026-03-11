package com.finaledgemind.final_edge_mind.tools

import com.finaledgemind.final_edge_mind.domain.services.RagService
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

/**
 * Exposes the Offline RAG pipeline (Phase 1) to the ReAct Loop (Phase 5).
 * The LLM can proactively decide to search documents if it lacks context.
 */
class SearchDocumentsTool(private val ragService: RagService) : AgentTool {
    
    override val name = "search_documents"
    
    override val description = "Searches the user's localized document database for information. Use this when the user asks a question about their files, notes, or uploaded documents."
    
    override val parameterSchema = """
        {
          "type": "object",
          "properties": {
            "query": { "type": "string", "description": "The specific question or keyword to search for in the documents" },
            "max_results": { "type": "integer", "description": "Number of document chunks to retrieve. Defaults to 3." }
          },
          "required": ["query"]
        }
    """.trimIndent()

    override suspend fun execute(params: JSONObject): String {
        return withContext(Dispatchers.IO) {
            try {
                if (!params.has("query")) {
                    return@withContext "Error: Missing required parameter 'query'."
                }

                val query = params.getString("query")
                val limit = params.optInt("max_results", 3)

                val results = ragService.query(query, limit)

                if (results.isEmpty()) {
                    "Observation: No relevant documents found matching the query '$query'."
                } else {
                    val formattedResults = results.mapIndexed { index, content ->
                        "[Context Chunk ${index + 1}]:\n$content\n"
                    }.joinToString("\n---\n")

                    "Observation: Retrieved the following context chunks:\n$formattedResults"
                }

            } catch (e: Exception) {
                "Error querying documents: ${e.message}"
            }
        }
    }
}
