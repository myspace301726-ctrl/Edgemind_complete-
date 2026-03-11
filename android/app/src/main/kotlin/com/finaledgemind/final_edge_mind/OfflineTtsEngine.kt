package com.finaledgemind.final_edge_mind

import android.content.Context
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.util.Log
import java.util.Locale
import java.util.UUID

/**
 * Offline TTS using Android TextToSpeech.
 * Streams sentence-by-sentence for low latency:
 * speaks each sentence as soon as it is available.
 */
class OfflineTtsEngine(private val context: Context) : TextToSpeech.OnInitListener {

    private var tts: TextToSpeech? = null
    private var ready = false
    private val tag = "OfflineTts"

    fun init() {
        tts = TextToSpeech(context, this)
    }

    override fun onInit(status: Int) {
        if (status == TextToSpeech.SUCCESS) {
            var result = tts?.setLanguage(Locale.US)
            if (result == TextToSpeech.LANG_MISSING_DATA || result == TextToSpeech.LANG_NOT_SUPPORTED) {
                Log.w(tag, "US English not supported, falling back to default locale")
                tts?.setLanguage(Locale.getDefault())
            }
            
            ready = true // Force ready, let Android handle internal fallbacks or network voices
            
            tts?.setSpeechRate(1.0f)
            tts?.setPitch(1.0f)
            Log.i(tag, "TTS ready (offline, locale: ${tts?.language})")
        } else {
            Log.e(tag, "TTS init failed with status: $status")
        }
    }

    /**
     * Speak [text] immediately.
     * Splits on sentence boundaries for streaming feel.
     */
    fun speak(text: String) {
        if (!ready) { Log.w(tag, "TTS not ready"); return }

        // Split into sentences for streaming playback
        val sentences = text.split(Regex("(?<=[.!?])\\s+"))
        sentences.forEach { sentence ->
            if (sentence.isNotBlank()) {
                tts?.speak(
                    sentence,
                    TextToSpeech.QUEUE_ADD,
                    null,
                    UUID.randomUUID().toString()
                )
            }
        }
    }

    fun stop() { tts?.stop() }

    fun close() {
        tts?.stop()
        tts?.shutdown()
    }
}
