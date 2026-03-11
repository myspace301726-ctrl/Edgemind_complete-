package com.finaledgemind.final_edge_mind.core.engines

import android.util.Log
import java.io.File
import kotlin.math.max

data class DocChunk(
    val parentText: String,
    val childChunks: List<String>,
    val sequencePosition: Int
)

/**
 * Semantic Parent-Child Document Chunker.
 * 
 * Instead of blind word cuts, it:
 * 1. Splits by paragraphs/newlines first (semantic boundaries).
 * 2. Groups into a large "Parent" chunk (e.g., ~1000 chars) for LLM context.
 * 3. Breaks the parent into smaller "Child" chunks (e.g., ~250 chars) for Vector search.
 */
class SemanticChunker {

    companion object {
        private const val TAG = "SemanticChunker"
        
        // Approximate character lengths (assuming ~5 chars per word)
        private const val PARENT_TARGET_LENGTH = 1200 
        private const val CHILD_TARGET_LENGTH = 300
        private const val PARENT_OVERLAP = 200
    }

    fun chunkText(content: String, logName: String): List<DocChunk> {
        if (content.isBlank()) return emptyList()

        Log.i(TAG, "Starting semantic chunking for: $logName (Length: ${content.length})")

        // 1. Initial split by double newlines (paragraphs), then further split very long paragraphs
        val paragraphs = mutableListOf<String>()
        content.split(Regex("\\n\\s*\\n")).forEach { rawPara ->
            val p = rawPara.trim().replace(Regex("\\s+"), " ")
            if (p.isNotBlank()) {
                // If a paragraph is still too long (> PARENT_TARGET_LENGTH), split it by sentences or characters
                if (p.length > PARENT_TARGET_LENGTH) {
                    paragraphs.addAll(splitLongParagraph(p))
                } else {
                    paragraphs.add(p)
                }
            }
        }

        val parents = mutableListOf<DocChunk>()
        var currentParentBuilder = java.lang.StringBuilder()
        var position = 0

        // 2. Assemble Parent Chunks
        for (i in paragraphs.indices) {
            val para = paragraphs[i]
            
            // Check if adding this paragraph exceeds target length
            if (currentParentBuilder.length + para.length > PARENT_TARGET_LENGTH && currentParentBuilder.isNotEmpty()) {
                // Current parent is full.
                createAndAddParent(parents, currentParentBuilder.toString().trim(), position++)
                
                // Start new parent with overlap from previous paragraphs
                currentParentBuilder = java.lang.StringBuilder()
                val overlapPara = getOverlap(paragraphs, i)
                currentParentBuilder.append(overlapPara).append("\n\n")
            }
            currentParentBuilder.append(para).append("\n\n")

            // Strict safety: if a single parent somehow gets too large despite splitting, force a cut
            if (currentParentBuilder.length > PARENT_TARGET_LENGTH * 2) {
                createAndAddParent(parents, currentParentBuilder.toString().trim(), position++)
                currentParentBuilder = java.lang.StringBuilder()
            }
        }

        // Add the last trailing parent if any
        if (currentParentBuilder.isNotEmpty()) {
            createAndAddParent(parents, currentParentBuilder.toString().trim(), position)
        }

        Log.i(TAG, "Chunking complete: Created ${parents.size} Parent chunks.")
        return parents
    }

    private fun createAndAddParent(parents: MutableList<DocChunk>, text: String, pos: Int) {
        if (text.isBlank()) return
        parents.add(
            DocChunk(
                parentText = text,
                childChunks = createChildChunks(text),
                sequencePosition = pos
            )
        )
    }

    /** Forcefully split a paragraph that has no double-newlines but is too large. */
    private fun splitLongParagraph(p: String): List<String> {
        val subParas = mutableListOf<String>()
        val sentences = p.split(Regex("(?<=[.!?])\\s+"))
        var current = java.lang.StringBuilder()

        for (s in sentences) {
            if (current.length + s.length > PARENT_TARGET_LENGTH && current.isNotEmpty()) {
                subParas.add(current.toString().trim())
                current = java.lang.StringBuilder()
            }
            current.append(s).append(" ")
        }
        if (current.isNotEmpty()) subParas.add(current.toString().trim())
        return subParas
    }

    /**
     * Splits a large parent block into smaller, precise blocks for embedding.
     * We split by single sentences/newlines to keep semantic meaning.
     */
    private fun createChildChunks(parentText: String): List<String> {
        val sentences = parentText.split(Regex("(?<=[.!?])\\s+"))
        val children = mutableListOf<String>()
        var currentChild = java.lang.StringBuilder()

        for (sentence in sentences) {
            if (currentChild.length + sentence.length > CHILD_TARGET_LENGTH && currentChild.isNotEmpty()) {
                children.add(currentChild.toString().trim())
                currentChild = java.lang.StringBuilder()
            }
            currentChild.append(sentence).append(" ")
        }
        
        if (currentChild.isNotEmpty()) {
            children.add(currentChild.toString().trim())
        }
        return children
    }

    /**
     * Grabs context from the immediately preceding paragraphs to hit the overlap target.
     */
    private fun getOverlap(paragraphs: List<String>, currentIndex: Int): String {
        var overlapText = ""
        var prevIndex = currentIndex - 1
        
        while (prevIndex >= 0 && overlapText.length < PARENT_OVERLAP) {
            overlapText = paragraphs[prevIndex] + "\n\n" + overlapText
            prevIndex--
        }
        return overlapText.trim()
    }
}
