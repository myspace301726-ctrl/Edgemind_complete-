package com.finaledgemind.final_edge_mind.tools

import android.content.Context
import android.provider.ContactsContract
import org.json.JSONObject

class ContactsTool(private val context: Context) : AgentTool {
    
    override val name = "find_contact"
    
    override val description = "Looks up a contact's phone number or email address by their name. Required before sending SMS or Emails if you don't know the exact address."
    
    override val parameterSchema = """
        {
          "type": "object",
          "properties": {
            "name": { "type": "string", "description": "The name of the person to search for (e.g., 'John', 'Sarah Smith')" }
          },
          "required": ["name"]
        }
    """.trimIndent()

    override suspend fun execute(params: JSONObject): String {
        return try {
            if (!params.has("name")) return "Error: Missing parameter 'name'"
            
            val queryName = params.getString("name")
            
            // Requires ContextCompat.checkSelfPermission(context, Manifest.permission.READ_CONTACTS) 
            // to be handled by the parent UI before agent invokes this tool.
            
            val projection = arrayOf(
                ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                ContactsContract.CommonDataKinds.Phone.NUMBER
            )

            val selection = "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME} LIKE ?"
            val selectionArgs = arrayOf("%$queryName%")

            val cursor = context.contentResolver.query(
                ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                projection,
                selection,
                selectionArgs,
                null
            )

            if (cursor == null || !cursor.moveToFirst()) {
                cursor?.close()
                return "Observation: No contact found matching '$queryName'."
            }

            val results = mutableListOf<String>()
            do {
                val nameIndex = cursor.getColumnIndex(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME)
                val numberIndex = cursor.getColumnIndex(ContactsContract.CommonDataKinds.Phone.NUMBER)
                
                if (nameIndex != -1 && numberIndex != -1) {
                    val foundName = cursor.getString(nameIndex)
                    val foundNumber = cursor.getString(numberIndex)
                    results.add("$foundName: $foundNumber")
                }
            } while (cursor.moveToNext() && results.size < 5) // Return up to 5 matches

            cursor.close()
            
            "Observation: Found contacts:\n${results.joinToString("\n")}"

        } catch (e: SecurityException) {
            "System Error: READ_CONTACTS permission denied. Ask the user to grant permission."
        } catch (e: Exception) {
            "System Error querying contacts: ${e.message}"
        }
    }
}
