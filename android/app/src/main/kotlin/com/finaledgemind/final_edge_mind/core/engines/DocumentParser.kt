package com.finaledgemind.final_edge_mind.core.engines

import android.content.Context
import android.util.Log
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.text.PDFTextStripper
import org.apache.poi.xwpf.extractor.XWPFWordExtractor
import org.apache.poi.xwpf.usermodel.XWPFDocument
import org.apache.poi.xssf.extractor.XSSFExcelExtractor
import org.apache.poi.xssf.usermodel.XSSFWorkbook
import java.io.File

class DocumentParser(private val context: Context, private val ocrEngine: OcrEngine) {

    companion object {
        private const val TAG = "DocumentParser"
    }

    suspend fun extractText(path: String, mimeType: String, isRagMode: Boolean = false): String {
        // Path Traversal Security Guard
        val file = File(path)
        val canonicalPath = file.canonicalPath
        val safeCachePath = context.cacheDir.canonicalPath
        val safeFilesPath = context.filesDir.canonicalPath
        
        if (!canonicalPath.startsWith(safeCachePath) && !canonicalPath.startsWith(safeFilesPath)) {
            Log.e(TAG, "SECURITY ALERT: Path traversal violation detected! Blocked access to: $canonicalPath")
            return "[System: Access Denied. Document outside secure sandbox.]"
        }

        return when {
            mimeType == "application/pdf" || path.endsWith(".pdf", true) ->
                extractPdf(path, isRagMode)

            mimeType.contains("wordprocessingml") || path.endsWith(".docx", true) ->
                extractDocx(path)

            mimeType.contains("spreadsheetml") || path.endsWith(".xlsx", true) ->
                extractXlsx(path)

            else -> {
                try { File(path).readText() } catch (e: Throwable) { "" }
            }
        }
    }

    private suspend fun extractPdf(path: String, isRagMode: Boolean): String {
        var text = ""
        val file = File(path)
        var pages = 1
        try {
            PDFBoxResourceLoader.init(context)
            val doc = PDDocument.load(file)
            val stripper = PDFTextStripper()
            text = stripper.getText(doc) ?: ""
            pages = doc.numberOfPages
            doc.close()
        } catch (e: Throwable) {
            Log.e(TAG, "PdfBox extraction failed: ${e.message ?: e.javaClass.simpleName}")
        }
        
        // If the text is very sparse (e.g. mostly images or scanned pages), fallback to ML Kit OCR
        // We use an intelligent heuristic of 100 characters per page. Less than that implies a scan.
        if (text.trim().length < (pages * 100)) {
            if (isRagMode) {
                Log.i(TAG, "PDF text is sparse (RAG Mode), falling back to high-fidelity Tesseract...")
                text = ocrEngine.extractPdfWithTesseract(file)
            } else {
                Log.i(TAG, "PDF text is sparse (Chat Mode), falling back to ML Kit OCR...")
                text = ocrEngine.extractPdfWithOcr(file)
            }
        }
        
        return text
    }

    private fun extractDocx(path: String): String {
        return try {
            val file = File(path)
            file.inputStream().use { input ->
                val doc = org.apache.poi.xwpf.usermodel.XWPFDocument(input)
                val extractor = org.apache.poi.xwpf.extractor.XWPFWordExtractor(doc)
                extractor.text
            }
        } catch (e: Throwable) {
            Log.e(TAG, "POI DOCX extraction failed: ${e.message}")
            ""
        }
    }

    private fun extractXlsx(path: String): String {
        return try {
            val file = File(path)
            file.inputStream().use { input ->
                val wb = org.apache.poi.xssf.usermodel.XSSFWorkbook(input)
                val sb = StringBuilder()
                for (i in 0 until wb.numberOfSheets) {
                    val sheet = wb.getSheetAt(i)
                    for (row in sheet) {
                        for (cell in row) {
                            sb.append(cell.toString()).append('\t')
                        }
                        sb.append('\n')
                    }
                }
                sb.toString()
            }
        } catch (e: Throwable) {
            Log.e(TAG, "POI XLSX extraction failed: ${e.message}")
            ""
        }
    }
}
