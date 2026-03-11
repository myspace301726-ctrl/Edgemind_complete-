package com.finaledgemind.final_edge_mind.core.engines

import android.app.ActivityManager
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import android.util.Log
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import com.googlecode.tesseract.android.TessBaseAPI
import kotlinx.coroutines.tasks.await
import java.io.File

class OcrEngine(private val context: Context) {

    companion object {
        private const val TAG = "OcrEngine"
    }

    suspend fun extractPdfWithTesseract(file: File): String {
        val sb = StringBuilder()
        
        // 0. Pre-Flight RAM Check (Safety Guard)
        val activityManager = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val memoryInfo = ActivityManager.MemoryInfo()
        activityManager.getMemoryInfo(memoryInfo)
        val availableMegs = memoryInfo.availMem / 1048576L
        
        Log.i(TAG, "Pre-Flight RAM Check: $availableMegs MB available.")
        if (availableMegs < 300) {
            Log.w(TAG, "SAFETY GUARD: Device in low memory state ($availableMegs MB). Bypassing Tesseract to prevent OOM crash. Downgrading to ML Kit.")
            return extractPdfWithOcr(file)
        }

        try {
            // 1. Ensure TessData exists
            val tessDataDir = File(context.filesDir, "tessdata")
            if (!tessDataDir.exists()) tessDataDir.mkdirs()
            val engTrained = File(tessDataDir, "eng.traineddata")
            if (!engTrained.exists()) {
                Log.i(TAG, "Copying eng.traineddata from assets...")
                context.assets.open("tessdata/eng.traineddata").use { input ->
                    engTrained.outputStream().use { output ->
                        input.copyTo(output)
                    }
                }
            }

            // 2. Initialize Tesseract
            val tess = TessBaseAPI()
            val initialized = tess.init(context.filesDir.absolutePath, "eng")
            if (!initialized) {
                Log.e(TAG, "Tesseract initialization failed! Falling back to ML Kit.")
                return extractPdfWithOcr(file)
            }

            // 3. Render and OCR pages
            val pfd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
            val renderer = PdfRenderer(pfd)

            for (i in 0 until renderer.pageCount) {
                val page = renderer.openPage(i)
                // Render at 2x scale
                val width = (page.width * 2.0).toInt()
                val height = (page.height * 2.0).toInt()
                val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                
                val canvas = Canvas(bitmap)
                canvas.drawColor(Color.WHITE)
                page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                
                tess.setImage(bitmap)
                val text = tess.utF8Text
                sb.append(text).append("\n\n")

                page.close()
                bitmap.recycle()
            }
            renderer.close()
            pfd.close()
            tess.recycle()

            Log.i(TAG, "Tesseract OCR successful! Extracted ${sb.length} characters.")
        } catch (e: Exception) {
            Log.e(TAG, "Tesseract OCR failed: ${e.message}")
            return extractPdfWithOcr(file) // Fallback to ML Kit
        }
        return sb.toString()
    }

    suspend fun extractPdfWithOcr(file: File): String {
        val sb = StringBuilder()
        try {
            val pfd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
            val renderer = PdfRenderer(pfd)
            val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)

            for (i in 0 until renderer.pageCount) {
                val page = renderer.openPage(i)
                // Render at high resolution for better OCR accuracy (2x scale)
                val width = (page.width * 2.5).toInt()
                val height = (page.height * 2.5).toInt()
                val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                
                // Draw white background
                val canvas = Canvas(bitmap)
                canvas.drawColor(Color.WHITE)
                
                // Render PDF content onto bitmap
                page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                
                // Run ML Kit OCR
                val image = InputImage.fromBitmap(bitmap, 0)
                val result = recognizer.process(image).await()
                sb.append(result.text).append("\n\n")
                
                page.close()
                bitmap.recycle()
            }
            renderer.close()
            pfd.close()
            Log.i(TAG, "ML Kit OCR successful! Extracted ${sb.length} characters.")
        } catch (e: Exception) {
            Log.e(TAG, "ML Kit OCR failed: ${e.message}")
        }
        return sb.toString()
    }
}
