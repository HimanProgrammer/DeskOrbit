package com.creativemind.cm_remote

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.os.Bundle
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Lets an allowed DeskOrbit viewer tap, swipe and type on this phone. Only
 * runs while the user has turned it on in Accessibility settings, and only
 * acts on events from an active, user-approved session.
 */
class ControlService : AccessibilityService() {
    private var downX = 0f
    private var downY = 0f
    private var downAt = 0L

    override fun onServiceConnected() { instance = this }
    override fun onDestroy() { instance = null; super.onDestroy() }
    override fun onUnbind(intent: android.content.Intent?): Boolean { instance = null; return super.onUnbind(intent) }
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}
    override fun onInterrupt() {}

    private fun px(e: Map<String, Any?>): Pair<Float, Float> {
        // Full screen including the navigation bar, which is what is captured.
        val dm = android.util.DisplayMetrics()
        @Suppress("DEPRECATION")
        (getSystemService(WINDOW_SERVICE) as android.view.WindowManager).defaultDisplay.getRealMetrics(dm)
        val x = ((e["x"] as? Number)?.toFloat() ?: 0f).coerceIn(0f, 1f) * dm.widthPixels
        val y = ((e["y"] as? Number)?.toFloat() ?: 0f).coerceIn(0f, 1f) * dm.heightPixels
        return x to y
    }

    private fun gesture(path: Path, ms: Long) {
        val g = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0, ms.coerceIn(1, 3000)))
            .build()
        dispatchGesture(g, null, null)
    }

    fun apply(e: Map<String, Any?>): Boolean {
        when (e["t"] as? String) {
            "tap" -> { val (x, y) = px(e); gesture(Path().apply { moveTo(x, y) }, 50) }
            "double" -> { val (x, y) = px(e); gesture(Path().apply { moveTo(x, y) }, 40)
                android.os.Handler(mainLooper).postDelayed({ gesture(Path().apply { moveTo(x, y) }, 40) }, 120) }
            "right" -> { val (x, y) = px(e); gesture(Path().apply { moveTo(x, y) }, 700) } // long press
            "down" -> { val (x, y) = px(e); downX = x; downY = y; downAt = System.currentTimeMillis() }
            "up" -> {
                val (x, y) = px(e)
                val ms = System.currentTimeMillis() - downAt
                gesture(Path().apply { moveTo(downX, downY); lineTo(x, y) }, ms.coerceIn(80, 2000))
            }
            "scroll" -> {
                val (x, y) = px(e)
                val dy = ((e["dy"] as? Number)?.toFloat() ?: 0f) * 6f
                gesture(Path().apply { moveTo(x, y); lineTo(x, (y + dy).coerceAtLeast(1f)) }, 120)
            }
            "text" -> typeText(e["s"] as? String ?: "")
            "key" -> when (e["k"] as? String) {
                "back" -> performGlobalAction(GLOBAL_ACTION_BACK)
                "home" -> performGlobalAction(GLOBAL_ACTION_HOME)
                "recents" -> performGlobalAction(GLOBAL_ACTION_RECENTS)
                "enter" -> rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
                    ?.performAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_IME_ENTER.id)
                "backspace" -> {
                    val node = rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
                    val cur = node?.text?.toString() ?: ""
                    if (node != null && cur.isNotEmpty()) setText(node, cur.dropLast(1))
                }
                else -> {}
            }
            else -> return false
        }
        return true
    }

    private fun typeText(s: String) {
        val node = rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT) ?: return
        val cur = if (node.isShowingHintText) "" else node.text?.toString() ?: ""
        setText(node, cur + s)
    }

    private fun setText(node: AccessibilityNodeInfo, value: String) {
        val args = Bundle()
        args.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, value)
        node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)
    }

    companion object {
        @Volatile var instance: ControlService? = null
    }
}
