package com.finaledgemind.final_edge_mind.tools

import android.content.Context
import android.content.Intent
import android.net.Uri
import org.json.JSONObject

class EmailTool(private val context: Context) : AgentTool {
    
    override val name = "send_email"
    
    override val description = "Composes an email. Requires an exact email address. If the user provides a name, you MUST first lookup their email using the search_contacts tool."
    
    override val parameterSchema = """
        {
          "type": "object",
          "properties": {
            "to_email": { "type": "string", "description": "The recipient's exact email address" },
            "subject": { "type": "string", "description": "The subject line of the email" },
            "body": { "type": "string", "description": "The main content/body of the email" }
          },
          "required": ["to_email", "subject", "body"]
        }
    """.trimIndent()

    override suspend fun execute(params: JSONObject): String {
        return try {
            if (!params.has("to_email") || !params.has("subject") || !params.has("body")) {
                return "Error: Missing required parameters ('to_email', 'subject', or 'body')."
            }

            val toEmail = params.getString("to_email")
            val subject = params.getString("subject")
            val body = params.getString("body")

            val intent = Intent(Intent.ACTION_SENDTO).apply {
                data = Uri.parse("mailto:") // Only email apps should handle this
                putExtra(Intent.EXTRA_EMAIL, arrayOf(toEmail))
                putExtra(Intent.EXTRA_SUBJECT, subject)
                putExtra(Intent.EXTRA_TEXT, body)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            context.startActivity(intent)

            "Success: Opened Email app with draft to $toEmail."
        } catch (e: Exception) {
            "Error launching Email app: ${e.message}"
        }
    }
}
