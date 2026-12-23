package nl.mennovanhout.nspanel_app

import android.util.Log
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import org.webrtc.PeerConnection

/**
 * WebRTC records from the moment a line to send on is connected, also with no
 * track on it. The switch for that is on the PeerConnection, which the plugin
 * keeps to itself: hence the reflection.
 */
object WebRtcRecorder {
    /** False when a connection could not be reached, so nothing was changed. */
    fun set(on: Boolean): Boolean = try {
        val handler = read(FlutterWebRTCPlugin.sharedSingleton, "methodCallHandler")
        val observers = read(handler!!, "mPeerConnectionObservers") as Map<*, *>
        val open = observers.values.mapNotNull { read(it!!, "peerConnection") as PeerConnection? }
        open.forEach { it.setAudioRecording(on) }
        open.isNotEmpty()
    } catch (e: Exception) {
        Log.w("nspanel", "WebRTC recorder: $e")
        false
    }

    private fun read(from: Any, field: String): Any? =
        from.javaClass.getDeclaredField(field).apply { isAccessible = true }.get(from)
}
