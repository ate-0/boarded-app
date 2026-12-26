package com.boardedapp.boarded

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Process
import android.os.SystemClock
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Starts Boarded again when it has stopped answering (lib/health/freeze_guard.dart
 * says when). A thread of its own: the app's cannot when it is frozen.
 */
class FreezeGuard(
    context: Context,
    private val log: File,
    private val look: Long,
    private val most: Int,
    private val tooYoung: Long,
) {
    private val app = context.applicationContext
    private val born = SystemClock.uptimeMillis()

    /** Whether Boarded is on screen: away from it, Android may pause it. */
    @Volatile var onScreen = true
        set(value) {
            missed = 0
            field = value
        }

    @Volatile private var missed = 0

    /** Alive after its first minute: one that freezes sooner would do so again. */
    @Volatile private var grown = false
    @Volatile private var stopped = false

    init {
        Thread({
            while (!stopped) {
                Thread.sleep(look)
                if (onScreen && !stopped && ++missed >= most) {
                    missed = 0
                    restart("no sign of life")
                }
            }
        }, "freeze guard").apply { isDaemon = true }.start()
    }

    fun beat() {
        missed = 0
        grown = SystemClock.uptimeMillis() - born >= tooYoung
    }

    fun stop() {
        stopped = true
    }

    fun restart(why: String) {
        if (!grown || stopped) return
        try {
            app.startActivity(
                Intent(app, RestartActivity::class.java)
                    .putExtra("pid", Process.myPid())
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
            )
            stopped = true
            val now = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(Date())
            log.appendText("$now FROZE $why\n")
        } catch (e: Exception) {
            // Better frozen than closed for good.
        }
    }
}

/** In a process of its own: closes the frozen Boarded, opens a new one and goes. */
class RestartActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val pid = intent.getIntExtra("pid", 0)
        if (pid > 0) Process.killProcess(pid)
        // Its window has to be gone, or the new one would open in the old process.
        Thread.sleep(400)
        startActivity(
            Intent(this, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
        )
        finish()
        Runtime.getRuntime().exit(0)
    }
}
