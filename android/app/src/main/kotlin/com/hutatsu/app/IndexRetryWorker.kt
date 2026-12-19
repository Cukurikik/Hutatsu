package com.hutatsu.app

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters

/**
 * B4: OS-scheduled wake-up for the managed-extension index
 * retry. Honest contract: this worker only stamps a "due"
 * marker (attempt + time) in local prefs. It never touches
 * the network, never installs anything, and never runs
 * arbitrary code — the real index fetch always happens in
 * Dart through the profile gate + signature checks when the
 * app next lives/resumes (or via the in-process timer).
 * WorkManager timing is opportunistic: `retryAt` is the
 * earliest time, not a promise; Doze/battery saver may
 * delay this, and a force-stop cancels it entirely. The
 * durable Dart-side record is what enforces the cooldown
 * across process death, not this worker.
 */
class IndexRetryWorker(ctx: Context, params: WorkerParameters) :
    CoroutineWorker(ctx, params) {

    override suspend fun doWork(): Result {
        val attempt = inputData.getInt(KEY_ATTEMPT, 0)
        if (attempt in 1..MAX_ATTEMPT) {
            applicationContext
                .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit()
                .putInt(KEY_DUE_ATTEMPT, attempt)
                .putLong(KEY_DUE_AT_MS, System.currentTimeMillis())
                .apply()
        }
        // Best-effort marker only: never Result.retry(), so a
        // dead origin cannot turn into a worker retry storm.
        return Result.success()
    }

    companion object {
        const val PREFS = "hutatsu_index_retry"
        const val KEY_ATTEMPT = "attempt"
        const val KEY_DUE_ATTEMPT = "dueAttempt"
        const val KEY_DUE_AT_MS = "dueAtMs"
        const val MAX_ATTEMPT = 12
    }
}
