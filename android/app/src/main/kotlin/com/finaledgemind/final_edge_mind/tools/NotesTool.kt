package com.finaledgemind.final_edge_mind.tools

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import org.json.JSONObject

class NotesTool(private val context: Context) : AgentTool {
    
    override val name = "create_note"
    
    override val description = "Creates a note by opening the user's notes app (Google Keep, Samsung Notes, etc.) with the content pre-filled. Before using this tool, show the user what you plan to save and ask for confirmation."
    
    override val parameterSchema = """
        {
          "type": "object",
          "properties": {
            "title": { "type": "string", "description": "The title/subject of the note" },
            "content": { "type": "string", "description": "The full content of the note" }
          },
          "required": ["title", "content"]
        }
    """.trimIndent()

    override suspend fun execute(params: JSONObject): String {
        return try {
            if (!params.has("title") || !params.has("content")) {
                return "Error: Missing required parameter 'title' or 'content'."
            }

            val title = params.getString("title")
            val content = params.getString("content")
            val fullText = "$title\n\n$content"

            val baseIntent = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_SUBJECT, title)
                putExtra(Intent.EXTRA_TEXT, fullText)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            // Try Google Keep first
            if (isAppInstalled("com.google.android.keep")) {
                val keepIntent = Intent(baseIntent).apply {
                    setPackage("com.google.android.keep")
                }
                context.startActivity(keepIntent)
                return "Success: Opened Google Keep with note titled '$title'. The user can review and save it."
            }

            // Try Samsung Notes
            if (isAppInstalled("com.samsung.android.app.notes")) {
                val samsungIntent = Intent(baseIntent).apply {
                    setPackage("com.samsung.android.app.notes")
                }
                context.startActivity(samsungIntent)
                return "Success: Opened Samsung Notes with note titled '$title'. The user can review and save it."
            }

            // Try Microsoft OneNote
            if (isAppInstalled("com.microsoft.office.onenote")) {
                val oneNoteIntent = Intent(baseIntent).apply {
                    setPackage("com.microsoft.office.onenote")
                }
                context.startActivity(oneNoteIntent)
                return "Success: Opened OneNote with note titled '$title'. The user can review and save it."
            }

            // Fallback to share chooser
            val chooser = Intent.createChooser(baseIntent, "Save note to...").apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(chooser)

            "Success: Opened app chooser with note titled '$title'. The user can pick a notes app to save it."
        } catch (e: Exception) {
            "Error creating note: ${e.message}"
        }
    }

    private fun isAppInstalled(packageName: String): Boolean {
        return try {
            context.packageManager.getPackageInfo(packageName, 0)
            true
        } catch (e: PackageManager.NameNotFoundException) {
            false
        }
    }
}
