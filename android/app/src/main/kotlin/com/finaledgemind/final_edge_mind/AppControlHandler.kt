package com.finaledgemind.final_edge_mind

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.util.Log

/**
 * Handles offline voice-command app launching.
 * Detects intent from text commands like:
 *   "open calculator", "open clock", "open camera"
 *
 * Uses Android system intents + PM resolution – no internet.
 */
class AppControlHandler(private val context: Context) {

    private val tag = "AppControl"

    private val systemIntents = mapOf(
        "calculator" to Intent("android.intent.action.MAIN").apply {
            addCategory("android.intent.category.APP_CALCULATOR") },
        "camera" to Intent("android.media.action.STILL_IMAGE_CAMERA"),
        "clock" to Intent("android.intent.action.MAIN").apply {
            addCategory("android.intent.category.APP_CLOCK") },
        "contacts" to Intent("android.intent.action.MAIN").apply {
            addCategory("android.intent.category.APP_CONTACTS") },
        "email" to Intent("android.intent.action.MAIN").apply {
            addCategory("android.intent.category.APP_EMAIL") },
        "browser" to Intent("android.intent.action.MAIN").apply {
            addCategory("android.intent.category.APP_BROWSER") },
        "gallery" to Intent(Intent.ACTION_VIEW).apply {
            setType("image/*") },
        "maps" to Intent("android.intent.action.VIEW").apply {
            setPackage("com.google.android.apps.maps") },
        "settings" to Intent("android.settings.SETTINGS"),
        "music" to Intent("android.intent.action.MAIN").apply {
            addCategory("android.intent.category.APP_MUSIC") },
    )

    fun launchApp(packageName: String): Boolean {
        // 1. Check if it's a known system intent keyword
        val key = packageName.lowercase().trim()
        val sysIntent = systemIntents[key]
        if (sysIntent != null) {
            return tryLaunchIntent(sysIntent)
        }

        // 2. Try by package name directly
        val launch = context.packageManager
            .getLaunchIntentForPackage(packageName)
        return if (launch != null) {
            tryLaunchIntent(launch)
        } else {
            // 3. Fuzzy match by app label
            val resolved = fuzzyFindPackage(packageName)
            if (resolved != null) {
                val i = context.packageManager.getLaunchIntentForPackage(resolved)
                if (i != null) tryLaunchIntent(i) else false
            } else {
                Log.w(tag, "App not found: $packageName")
                false
            }
        }
    }

    private fun tryLaunchIntent(intent: Intent): Boolean {
        return try {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(intent)
            true
        } catch (e: Exception) {
            Log.e(tag, "Launch failed: ${e.message}")
            false
        }
    }

    private fun fuzzyFindPackage(name: String): String? {
        val pm = context.packageManager
        val apps = pm.getInstalledApplications(PackageManager.GET_META_DATA)
        val lower = name.lowercase()
        return apps.firstOrNull { app ->
            pm.getApplicationLabel(app).toString().lowercase().contains(lower)
        }?.packageName
    }
}
