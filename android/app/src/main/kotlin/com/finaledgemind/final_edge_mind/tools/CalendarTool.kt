package com.finaledgemind.final_edge_mind.tools

import android.content.Context
import android.content.Intent
import android.provider.CalendarContract
import org.json.JSONObject
import java.util.Calendar

class CalendarTool(private val context: Context) : AgentTool {
    
    override val name = "create_calendar_event"
    
    override val description = "Creates an event in the user's default calendar app. Used for scheduling meetings, reminders, or blocking time."
    
    override val parameterSchema = """
        {
          "type": "object",
          "properties": {
            "title": { "type": "string", "description": "Title of the event" },
            "description": { "type": "string", "description": "Details or notes about the event" },
            "start_time_ms": { "type": "integer", "description": "Start time in milliseconds since epoch. If omitted, uses current time." },
            "duration_minutes": { "type": "integer", "description": "Length of the event in minutes. Defaults to 60." }
          },
          "required": ["title"]
        }
    """.trimIndent()

    override suspend fun execute(params: JSONObject): String {
        return try {
            if (!params.has("title")) {
                return "Error: Missing required parameter 'title'."
            }

            val title = params.getString("title")
            val description = params.optString("description", "")
            
            // Default to current time if no start time provided
            val startTimeMs = if (params.has("start_time_ms")) {
                params.getLong("start_time_ms")
            } else {
                Calendar.getInstance().timeInMillis
            }

            val durationMinutes = params.optInt("duration_minutes", 60)
            val endTimeMs = startTimeMs + (durationMinutes * 60 * 1000)

            val intent = Intent(Intent.ACTION_INSERT).apply {
                data = CalendarContract.Events.CONTENT_URI
                putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, startTimeMs)
                putExtra(CalendarContract.EXTRA_EVENT_END_TIME, endTimeMs)
                putExtra(CalendarContract.Events.TITLE, title)
                putExtra(CalendarContract.Events.DESCRIPTION, description)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            context.startActivity(intent)

            "Success: Opened Calendar to create event '$title'."
        } catch (e: Exception) {
            "Error opening calendar: ${e.message}"
        }
    }
}
