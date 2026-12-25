package nl.mennovanhout.nspanel_app

/**
 * Pure input gate. Times use Android uptime, including MotionEvent.downTime.
 *
 * Only the finger that wakes the display is kept from the dashboard: one that
 * comes down on a lit screen means what it touches.
 */
class WakeTouchGuard(private val now: () -> Long, initiallyInteractive: Boolean) {
    var interactive = initiallyInteractive
        private set
    var until = if (initiallyInteractive) now() + DARK_MS else Long.MAX_VALUE
        private set
    private var gesture = false
    private var blocked = false
    private var forwarded = false

    /**
     * Returns true exactly when Flutter must receive CANCEL for an old gesture.
     * [since]: when the display was switched on; the news of it can be 500 ms old.
     */
    fun screen(on: Boolean, since: Long = now()): Boolean {
        if (on == interactive) return false
        interactive = on
        until = if (on) since + DARK_MS else Long.MAX_VALUE
        val cancel = !on && forwarded
        if (!on) {
            blocked = true
            forwarded = false
        }
        return cancel
    }

    /** After a touch on the screensaver: its bounce is not a second touch. */
    fun protect() { until = maxOf(until.takeUnless { it == Long.MAX_VALUE } ?: 0, now() + BOUNCE_MS) }

    /** start = first DOWN, finish = final UP/CANCEL; all other fingers share the gate. */
    fun allow(start: Boolean, finish: Boolean, downTime: Long, saver: Boolean): Boolean {
        if (start) {
            gesture = true
            blocked = !interactive || saver || downTime < until
            forwarded = !blocked
        }
        val allow = gesture && !blocked && interactive
        if (finish) { gesture = false; forwarded = false; blocked = false }
        return allow
    }

    fun cancel(): Boolean {
        val result = forwarded
        forwarded = false
        blocked = true
        gesture = false
        return result
    }

    companion object {
        /** From the display switched on to the backlight: 500 to 600 ms on the panel. */
        const val DARK_MS = 500L
        const val BOUNCE_MS = 200L
    }
}
