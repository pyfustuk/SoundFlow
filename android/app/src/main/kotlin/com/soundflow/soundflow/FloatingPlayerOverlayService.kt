package com.soundflow.soundflow

import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.text.TextUtils
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * Clean, studio-minimal floating mini-player overlay for SoundFlow Android.
 * Draggable card with brushed gold accent border, Prev/Play-Pause/Next,
 * Expand-to-app and Dismiss controls, plus live progress indicator.
 */
class FloatingPlayerOverlayService : Service() {
    companion object {
        const val ACTION_START = "com.soundflow.soundflow.OVERLAY_START"
        const val ACTION_STOP = "com.soundflow.soundflow.OVERLAY_STOP"

        @Volatile
        var instance: FloatingPlayerOverlayService? = null

        var onOverlayAction: ((String) -> Unit)? = null
    }

    private lateinit var windowManager: WindowManager
    private val mainHandler = Handler(Looper.getMainLooper())
    private var density = 3f

    private var rootView: LinearLayout? = null
    private var params: WindowManager.LayoutParams? = null
    private var titleView: TextView? = null
    private var artistView: TextView? = null
    private var playPauseBtn: TextView? = null
    private var progressBar: ProgressBar? = null
    private var modeLabelView: TextView? = null

    private var styleMode: String = "card" // card | pill
    private var overlayOpacity: Float = 0.96f

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        density = resources.displayMetrics.density
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopSelf()
            return START_NOT_STICKY
        }
        val title = intent?.getStringExtra("title") ?: "SoundFlow"
        val artist = intent?.getStringExtra("artist") ?: ""
        val isPlaying = intent?.getBooleanExtra("isPlaying", false) ?: false
        val progress = intent?.getIntExtra("progress", 0) ?: 0
        styleMode = intent?.getStringExtra("style") ?: styleMode
        overlayOpacity = intent?.getFloatExtra("opacity", overlayOpacity) ?: overlayOpacity

        showOrUpdateView()
        updateState(title, artist, isPlaying, progress, null)
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        removeView()
        instance = null
        onOverlayAction?.invoke("closed")
        super.onDestroy()
    }

    private fun overlayWindowType(): Int {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }
    }

    private fun dp(v: Int): Int = (v * density).roundToInt()

    private fun showOrUpdateView() {
        if (rootView != null) {
            applyStyle()
            return
        }

        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            elevation = dp(10).toFloat()
        }

        val topRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12), dp(9), dp(8), dp(8))
        }

        // Accent vertical bar badge
        val badge = FrameLayout(this).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = dp(9).toFloat()
                setColor(Color.parseColor("#262015"))
                setStroke(dp(1), Color.parseColor("#55E5A93C"))
            }
        }
        val waveText = TextView(this).apply {
            text = "≡"
            textSize = 16f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setTextColor(Color.parseColor("#E5A93C"))
        }
        badge.addView(
            waveText,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        )
        topRow.addView(badge, LinearLayout.LayoutParams(dp(34), dp(34)))

        // Track title + artist (clickable to open app, draggable to move)
        val infoCol = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(10), 0, dp(6), 0)
        }
        val tView = TextView(this).apply {
            text = "SoundFlow"
            textSize = 12.5f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.parseColor("#F5F4F0"))
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
        }
        val aView = TextView(this).apply {
            text = ""
            textSize = 11f
            setTextColor(Color.parseColor("#9A99A0"))
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
        }
        val mView = TextView(this).apply {
            text = ""
            textSize = 9.5f
            setTextColor(Color.parseColor("#E5A93C"))
            visibility = View.GONE
        }
        infoCol.addView(tView)
        infoCol.addView(aView)
        infoCol.addView(mView)
        topRow.addView(
            infoCol,
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        )

        fun makeCtrlBtn(symbol: String, colorHex: String, sizeSp: Float, action: String): TextView {
            return TextView(this).apply {
                text = symbol
                textSize = sizeSp
                typeface = Typeface.DEFAULT_BOLD
                gravity = Gravity.CENTER
                setTextColor(Color.parseColor(colorHex))
                setPadding(dp(6), dp(4), dp(6), dp(4))
                setOnClickListener { onOverlayAction?.invoke(action) }
            }
        }

        val prevBtn = makeCtrlBtn("‹", "#F5F4F0", 20f, "prev")
        val playBtn = makeCtrlBtn("▶", "#E5A93C", 18f, "play_pause")
        val nextBtn = makeCtrlBtn("›", "#F5F4F0", 20f, "next")
        val closeBtn = makeCtrlBtn("×", "#9A99A0", 17f, "close")

        topRow.addView(prevBtn, LinearLayout.LayoutParams(dp(28), dp(34)))
        topRow.addView(playBtn, LinearLayout.LayoutParams(dp(34), dp(34)))
        topRow.addView(nextBtn, LinearLayout.LayoutParams(dp(28), dp(34)))
        topRow.addView(closeBtn, LinearLayout.LayoutParams(dp(26), dp(34)))

        val bar = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            max = 1000
            progress = 0
            progressDrawable = android.graphics.drawable.LayerDrawable(
                arrayOf(
                    GradientDrawable().apply {
                        setColor(Color.parseColor("#2B2B33"))
                        cornerRadius = dp(2).toFloat()
                    },
                    android.graphics.drawable.ClipDrawable(
                        GradientDrawable().apply {
                            setColor(Color.parseColor("#E5A93C"))
                            cornerRadius = dp(2).toFloat()
                        },
                        Gravity.START,
                        android.graphics.drawable.ClipDrawable.HORIZONTAL
                    )
                )
            )
        }

        container.addView(topRow)
        container.addView(
            bar,
            LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(3))
        )

        val widthPx = if (styleMode == "pill") dp(248) else dp(308)
        val lp = WindowManager.LayoutParams(
            widthPx,
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
            y = dp(90)
        }

        // Smooth drag-to-move on badge & text area; tap opens SoundFlow
        var startX = 0
        var startY = 0
        var rawStartX = 0f
        var rawStartY = 0f
        var moved = false

        val dragListener = View.OnTouchListener { _, event ->
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    startX = lp.x
                    startY = lp.y
                    rawStartX = event.rawX
                    rawStartY = event.rawY
                    moved = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = (event.rawX - rawStartX).roundToInt()
                    val dy = (event.rawY - rawStartY).roundToInt()
                    if (abs(dx) > dp(6) || abs(dy) > dp(6)) {
                        moved = true
                    }
                    if (moved) {
                        lp.x = startX + dx
                        lp.y = (startY + dy).coerceAtLeast(dp(24))
                        try {
                            windowManager.updateViewLayout(container, lp)
                        } catch (_: Throwable) {}
                    }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    if (!moved) {
                        val openIntent = Intent(this, MainActivity::class.java).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                        }
                        startActivity(openIntent)
                        onOverlayAction?.invoke("open_app")
                    }
                    true
                }
                else -> false
            }
        }
        badge.setOnTouchListener(dragListener)
        infoCol.setOnTouchListener(dragListener)

        rootView = container
        params = lp
        titleView = tView
        artistView = aView
        playPauseBtn = playBtn
        progressBar = bar
        modeLabelView = mView

        applyStyle()
        try {
            windowManager.addView(container, lp)
        } catch (_: Throwable) {
            rootView = null
            params = null
        }
    }

    private fun applyStyle() {
        val view = rootView ?: return
        val lp = params ?: return
        lp.width = if (styleMode == "pill") dp(248) else dp(308)
        artistView?.visibility = if (styleMode == "pill") View.GONE else View.VISIBLE
        view.background = GradientDrawable().apply {
            shape = GradientDrawable.RECTANGLE
            cornerRadius = dp(if (styleMode == "pill") 22 else 16).toFloat()
            setColor(Color.argb((overlayOpacity.coerceIn(0.6f, 1f) * 245f).roundToInt(), 21, 21, 26))
            setStroke(dp(1), Color.parseColor("#66E5A93C"))
        }
        try {
            windowManager.updateViewLayout(view, lp)
        } catch (_: Throwable) {}
    }

    fun updateState(
        title: String,
        artist: String,
        isPlaying: Boolean,
        progress: Int,
        style: String? = null,
        loopBadge: String? = null
    ) {
        mainHandler.post {
            if (style != null && style != styleMode) {
                styleMode = style
                applyStyle()
            }
            titleView?.text = title.ifBlank { "SoundFlow" }
            artistView?.text = artist
            playPauseBtn?.text = if (isPlaying) "❚❚" else "▶"
            progressBar?.progress = progress.coerceIn(0, 1000)
            if (!loopBadge.isNullOrBlank()) {
                modeLabelView?.text = loopBadge
                modeLabelView?.visibility = View.VISIBLE
            } else {
                modeLabelView?.visibility = View.GONE
            }
        }
    }

    private fun removeView() {
        rootView?.let {
            try { windowManager.removeView(it) } catch (_: Throwable) {}
        }
        rootView = null
        params = null
    }
}
