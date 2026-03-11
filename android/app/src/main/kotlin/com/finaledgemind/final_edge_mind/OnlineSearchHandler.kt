package com.finaledgemind.final_edge_mind

import android.content.Context
import android.util.Log
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONObject

/**
 * Online search handler – ONLY ever used when the user explicitly
 * triggers search mode.
 *
 * Uses DuckDuckGo Instant Answer API (JSON) for clean, ad-free summaries.
 * Falls back to HTML scraping with ad filtering if the API returns no results.
 */
class OnlineSearchHandler(private val context: Context) {

    private val tag = "OnlineSearch"
    private val scope = CoroutineScope(Dispatchers.IO)

    // O5: In-memory search cache (50 entries) to avoid duplicate network calls
    private val searchCache = android.util.LruCache<String, String>(50)

    private val client = OkHttpClient.Builder()
        .addInterceptor(NetworkGuard.interceptor)
        .build()

    fun search(query: String, onResult: (String) -> Unit) {
        scope.launch {
            // O5: Check cache first
            val cacheKey = query.trim().lowercase()
            val cached = searchCache.get(cacheKey)
            if (cached != null) {
                Log.d(tag, "Cache hit for: $query")
                onResult(cached)
                return@launch
            }

            NetworkGuard.allowSearch()
            try {
                // Step 1: DuckDuckGo Instant Answer API (no ads, clean JSON)
                val apiResult = tryInstantAnswerApi(query)
                if (apiResult.isNotBlank()) {
                    Log.i(tag, "API result for '$query': ${apiResult.take(100)}...")
                    searchCache.put(cacheKey, apiResult)
                    onResult(apiResult)
                    return@launch
                }

                // Step 2: DuckDuckGo HTML scraping with ad filtering
                val htmlResult = tryHtmlScraping(query)
                if (htmlResult.isNotBlank()) {
                    Log.i(tag, "HTML result for '$query': ${htmlResult.take(100)}...")
                    searchCache.put(cacheKey, htmlResult)
                    onResult(htmlResult)
                    return@launch
                }

                // Step 3: O5 - Wikipedia API fallback
                val wikiResult = tryWikipediaApi(query)
                if (wikiResult.isNotBlank()) {
                    Log.i(tag, "Wikipedia result for '$query': ${wikiResult.take(100)}...")
                    searchCache.put(cacheKey, wikiResult)
                    onResult(wikiResult)
                    return@launch
                }

                onResult("[No search results found for: $query. Try a different query.]")

            } catch (e: Exception) {
                Log.e(tag, "Search error: ${e.message}")
                onResult("[Search error: ${e.message}]")
            } finally {
                NetworkGuard.block()
            }
        }
    }

    /** DuckDuckGo Instant Answer API - returns clean, structured answers */
    private fun tryInstantAnswerApi(query: String): String {
        try {
            val url = "https://api.duckduckgo.com/?q=${
                java.net.URLEncoder.encode(query, "UTF-8")
            }&format=json&no_html=1&skip_disambig=1"

            val request = Request.Builder()
                .url(url)
                .header("User-Agent", "EdgeMind/1.0")
                .build()

            val resp = client.newCall(request).execute()
            val body = resp.body?.string() ?: return ""

            val json = JSONObject(body)

            val sb = StringBuilder()

            // Abstract (main answer)
            val abstract = json.optString("AbstractText", "").trim()
            if (abstract.isNotBlank()) {
                sb.append(abstract)
                val source = json.optString("AbstractSource", "")
                if (source.isNotBlank()) {
                    sb.append("\n\n— Source: $source")
                }
                return sb.toString()
            }

            // Answer (quick facts)
            val answer = json.optString("Answer", "").trim()
            if (answer.isNotBlank()) {
                return answer
            }

            // Related Topics
            val relatedTopics = json.optJSONArray("RelatedTopics")
            if (relatedTopics != null && relatedTopics.length() > 0) {
                val results = mutableListOf<String>()
                for (i in 0 until minOf(relatedTopics.length(), 3)) {
                    val topic = relatedTopics.optJSONObject(i) ?: continue
                    val text = topic.optString("Text", "").trim()
                    if (text.isNotBlank()) {
                        results.add("• $text")
                    }
                }
                if (results.isNotEmpty()) {
                    return results.joinToString("\n\n")
                }
            }

        } catch (e: Exception) {
            Log.w(tag, "Instant Answer API failed: ${e.message}")
        }
        return ""
    }

    /** HTML scraping fallback with ad filtering */
    private fun tryHtmlScraping(query: String): String {
        val url = "https://html.duckduckgo.com/html/?q=${
            java.net.URLEncoder.encode(query, "UTF-8")
        }"

        val request = Request.Builder()
            .url(url)
            .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
            .build()
        val resp = client.newCall(request).execute()
        val body = resp.body?.string() ?: ""

        return parseHtmlResponse(body)
    }

    private fun parseHtmlResponse(html: String): String {
        return try {
            // First, remove all ad results (they have class="result--ad" or "result__a--ad")
            val cleanHtml = html
                .replace(Regex("""<div[^>]*class="[^"]*result--ad[^"]*"[^>]*>.*?</div>""", RegexOption.DOT_MATCHES_ALL), "")

            // Extract only organic result snippets
            val snippetRegex = Regex("""<a class="result__snippet"[^>]*>(.*?)</a>""", RegexOption.DOT_MATCHES_ALL)
            val matches = snippetRegex.findAll(cleanHtml).take(3).toList()

            if (matches.isNotEmpty()) {
                val sb = StringBuilder()
                matches.forEach { match ->
                    var text = match.groupValues[1]
                    // Strip all HTML tags
                    text = text.replace(Regex("<[^>]*>"), "")
                    text = android.text.Html.fromHtml(text, android.text.Html.FROM_HTML_MODE_LEGACY).toString().trim()
                    if (text.isNotBlank() && text.length > 20) { // Skip short ad-like snippets
                        sb.append("• ").append(text).append("\n\n")
                    }
                }
                sb.toString().trim()
            } else {
                Log.w(tag, "HTML parsing found no organic snippets.")
                ""
            }
        } catch (e: Exception) {
            Log.e(tag, "Parse error: ${e.message}")
            ""
        }
    }

    /** O5: Wikipedia REST API fallback — clean article summaries */
    private fun tryWikipediaApi(query: String): String {
        return try {
            val url = "https://en.wikipedia.org/api/rest_v1/page/summary/${
                java.net.URLEncoder.encode(query.replace(" ", "_"), "UTF-8")
            }"

            val request = Request.Builder()
                .url(url)
                .header("User-Agent", "EdgeMind/1.0 (offline AI assistant)")
                .build()

            val resp = client.newCall(request).execute()
            if (resp.code != 200) return ""

            val body = resp.body?.string() ?: return ""
            val json = JSONObject(body)

            val extract = json.optString("extract", "").trim()
            if (extract.isNotBlank() && extract.length > 50) {
                val title = json.optString("title", query)
                "$extract\n\n— Source: Wikipedia ($title)"
            } else ""
        } catch (e: Exception) {
            Log.w(tag, "Wikipedia API failed: ${e.message}")
            ""
        }
    }
}
