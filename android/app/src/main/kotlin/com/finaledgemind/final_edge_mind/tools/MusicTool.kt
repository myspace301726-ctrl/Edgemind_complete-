package com.finaledgemind.final_edge_mind.tools

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import org.json.JSONObject

class MusicTool(private val context: Context) : AgentTool {
    
    override val name = "play_music"
    
    override val description = "Plays a song or artist on Spotify or YouTube. This works by launching local app intents and works perfectly offline. Do not refuse to play music due to offline status."
    
    override val parameterSchema = """
        {
          "type": "object",
          "properties": {
            "song": { "type": "string", "description": "The song name, artist, or search query (e.g., 'Shape of You by Ed Sheeran')" },
            "platform": { "type": "string", "description": "The platform to play on: 'spotify' or 'youtube'" }
          },
          "required": ["song", "platform"]
        }
    """.trimIndent()

    override suspend fun execute(params: JSONObject): String {
        return try {
            if (!params.has("song") || !params.has("platform")) {
                return "Error: Missing required parameter 'song' or 'platform'."
            }

            val song = params.getString("song")
            val platform = params.getString("platform").lowercase()

            when (platform) {
                "spotify" -> openSpotify(song)
                "youtube" -> openYouTube(song)
                else -> "Error: Unknown platform '$platform'. Please use 'spotify' or 'youtube'."
            }
        } catch (e: Exception) {
            "Error playing music: ${e.message}"
        }
    }

    private fun openSpotify(song: String): String {
        // Try Spotify app first with search URI
        val spotifyIntent = Intent(Intent.ACTION_VIEW).apply {
            data = Uri.parse("spotify:search:$song")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }

        return if (isAppInstalled("com.spotify.music")) {
            spotifyIntent.setPackage("com.spotify.music")
            context.startActivity(spotifyIntent)
            "Success: Opened Spotify to search for '$song'."
        } else {
            // Fallback to Spotify web search
            val webIntent = Intent(Intent.ACTION_VIEW).apply {
                data = Uri.parse("https://open.spotify.com/search/${Uri.encode(song)}")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(webIntent)
            "Success: Opened Spotify web to search for '$song' (app not installed)."
        }
    }

    private fun openYouTube(song: String): String {
        // Try YouTube app first with search
        val youtubeIntent = Intent(Intent.ACTION_SEARCH).apply {
            setPackage("com.google.android.youtube")
            putExtra("query", song)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }

        return if (isAppInstalled("com.google.android.youtube")) {
            context.startActivity(youtubeIntent)
            "Success: Opened YouTube to search for '$song'."
        } else {
            // Fallback to YouTube web search
            val webIntent = Intent(Intent.ACTION_VIEW).apply {
                data = Uri.parse("https://www.youtube.com/results?search_query=${Uri.encode(song)}")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(webIntent)
            "Success: Opened YouTube web to search for '$song' (app not installed)."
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
