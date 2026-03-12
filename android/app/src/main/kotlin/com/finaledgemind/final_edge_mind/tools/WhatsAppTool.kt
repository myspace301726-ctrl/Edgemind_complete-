package com.finaledgemind.final_edge_mind.tools

import android.content.Context
import android.content.Intent
import android.net.Uri
import org.json.JSONObject

class WhatsAppTool(private val context: Context) : AgentTool {
    
    override val name = "send_whatsapp"
    
    override val description = "Sends a message via WhatsApp. You MUST use the search_contacts tool first to find the exact phone number."
    
    override val parameterSchema = """
        {
          "type": "object",
          "properties": {
            "phone_number": { "type": "string", "description": "Phone number including country code, but WITHOUT the '+' sign (e.g., 1234567890)" },
            "message": { "type": "string", "description": "The content of the WhatsApp message" }
          },
          "required": ["phone_number", "message"]
        }
    """.trimIndent()

    override suspend fun execute(params: JSONObject): String {
        return try {
            if (!params.has("phone_number") || !params.has("message")) {
                return "Error: Missing required parameter 'phone_number' or 'message'."
            }

            val rawNumberStr = params.getString("phone_number")
            
            if (rawNumberStr.any { it.isLetter() }) {
                return "Error: '$rawNumberStr' is a name, not a phone number. You MUST call search_contacts first: {\"action\": \"search_contacts\", \"parameters\": {\"name\": \"$rawNumberStr\"}}. Then use the returned phone number to send the WhatsApp message."
            }

            // WhatsApp's wa.me API requires numbers without the '+' symbol
            val rawNumber = rawNumberStr.replace("+", "").replace(" ", "").replace("-", "")
            val message = params.getString("message")

            // Encode message for URI
            val encodedMessage = Uri.encode(message)
            
            val intent = Intent(Intent.ACTION_VIEW).apply {
                data = Uri.parse("https://wa.me/$rawNumber?text=$encodedMessage")
                setPackage("com.whatsapp")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            // Fallback if WhatsApp isn't installed
            if (intent.resolveActivity(context.packageManager) != null) {
                context.startActivity(intent)
                "Success: Opened WhatsApp with drafted message to $rawNumber."
            } else {
                "Error: WhatsApp application is not installed on this device."
            }
        } catch (e: Exception) {
            "Error launching WhatsApp: ${e.message}"
        }
    }
}
