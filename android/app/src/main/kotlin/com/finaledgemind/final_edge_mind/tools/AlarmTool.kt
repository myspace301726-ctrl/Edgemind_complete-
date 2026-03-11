package com.finaledgemind.final_edge_mind.tools

import android.content.Context
import android.content.Intent
import android.provider.AlarmClock
import org.json.JSONObject

class AlarmTool(private val context: Context) : AgentTool {
    
    override val name = "set_alarm"
    
    override val description = "Sets an alarm on the user's phone for a specific time."
    
    override val parameterSchema = """
        {
          "type": "object",
          "properties": {
            "hour": { "type": "integer", "description": "Hour of the day (0-23)" },
            "minute": { "type": "integer", "description": "Minute of the hour (0-59)" },
            "label": { "type": "string", "description": "Optional label for the alarm" }
          },
          "required": ["hour", "minute"]
        }
    """.trimIndent()

    override suspend fun execute(params: JSONObject): String {
        return try {
            if (!params.has("hour") || !params.has("minute")) {
                return "Error: Missing required parameters 'hour' or 'minute'."
            }

            val hour = params.getInt("hour")
            val minute = params.getInt("minute")
            val label = params.optString("label", "EdgeMind Alarm")

            val intent = Intent(AlarmClock.ACTION_SET_ALARM).apply {
                putExtra(AlarmClock.EXTRA_HOUR, hour)
                putExtra(AlarmClock.EXTRA_MINUTES, minute)
                putExtra(AlarmClock.EXTRA_MESSAGE, label)
                putExtra(AlarmClock.EXTRA_SKIP_UI, true) // Execute silently in background
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            // Requires com.android.alarm.permission.SET_ALARM in manifest
            context.startActivity(intent)

            "Success: Alarm set for $hour:$minute with label '$label'."
        } catch (e: Exception) {
            "Error setting alarm: ${e.message}"
        }
    }
}
