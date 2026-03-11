package com.finaledgemind.final_edge_mind

import okhttp3.Interceptor
import okhttp3.Response
import java.io.IOException

/**
 * Enforces offline-by-default at the OkHttp interceptor level.
 *
 * Network calls are BLOCKED by default.
 * Use [allowSearch] to permit multiple calls for a single search operation
 * (DDG API → DDG HTML → Wikipedia), then [block] to re-lock.
 *
 * This ensures no background or accidental network usage.
 */
object NetworkGuard {

    @Volatile private var allowed = false

    /** Allow network access until explicitly blocked again. */
    fun allowSearch() { allowed = true }

    /** Legacy single-call permit (kept for backward compat). */
    fun allowNext() { allowed = true }

    /** Re-block all network access. */
    fun block() { allowed = false }

    val interceptor = Interceptor { chain ->
        if (!allowed) {
            throw IOException("NetworkGuard: network access is BLOCKED. " +
                "Only explicit user searches may use the network.")
        }
        // Don't consume the permit here — let block() handle it
        chain.proceed(chain.request())
    }
}
