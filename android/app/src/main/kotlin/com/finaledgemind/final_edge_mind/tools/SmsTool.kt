package com.finaledgemind.final_edge_mind.tools

import android.content.Context
import android.content.Intent
import android.net.Uri
import org.json.JSONObject

class SmsTool(private val context: Context) : AgentTool {
    
    override val name = "send_sms"
    
    override val description = "Composes an SMS message. You MUST use the search_contacts tool first to find the exact phone number."
    
    override val parameterSchema = """
        {
          "type": "object",
          "properties": {
            "phone_number": { "type": "string", "description": "The exact phone number to send the message to" },
            "message": { "type": "string", "description": "The content of the text message" }
          },
          "required": ["phone_number", "message"]
        }
    """.trimIndent()

    override suspend fun execute(params: JSONObject): String {
        return try {
            if (!params.has("phone_number") || !params.has("message")) {
                return "Error: Missing parameter 'phone_number' or 'message'."
            }

            val phoneNumber = params.getString("phone_number")
            
            if (phoneNumber.any { it.isLetter() }) {
                return "Error: '$phoneNumber' looks like a name, not a valid phone number. You MUST use the 'search_contacts' tool first to find the phone number for this person before sending an SMS."
            }

            val message = params.getString("message")

            // We use ACTION_SENDTO so the user explicitly sees the message 
            // before sending (safer than silent SmsManager)
            val intent = Intent(Intent.ACTION_SENDTO).apply {
                data = Uri.parse("smsto:$phoneNumber")
                putExtra("sms_body", message)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            context.startActivity(intent)

            "Success: Opened SMS app to send message to $phoneNumber."
        } catch (e: Exception) {
            "Error launching SMS: ${e.message}"
        }
    }
}
