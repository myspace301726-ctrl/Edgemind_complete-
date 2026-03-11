package com.finaledgemind.final_edge_mind.tools

import android.content.Context
import android.hardware.camera2.CameraManager
import org.json.JSONObject

class TorchTool(private val context: Context) : AgentTool {
    
    override val name = "toggle_torch"
    
    override val description = "Turns the device flashlight (torch) on or off."
    
    override val parameterSchema = """
        {
          "type": "object",
          "properties": {
            "state": { "type": "boolean", "description": "True to turn on, false to turn off" }
          },
          "required": ["state"]
        }
    """.trimIndent()

    override suspend fun execute(params: JSONObject): String {
        return try {
            if (!params.has("state")) return "Error: Missing parameter 'state'"
            
            val state = params.getBoolean("state")
            val cameraManager = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
            val cameraId = cameraManager.cameraIdList.firstOrNull() 
                ?: return "Error: No camera found on this device."
                
            cameraManager.setTorchMode(cameraId, state)

            "Observation: Flastlight (Torch) turned ${if (state) "ON" else "OFF"}."
        } catch (e: Exception) {
            "System Error toggling torch: ${e.message}"
        }
    }
}
