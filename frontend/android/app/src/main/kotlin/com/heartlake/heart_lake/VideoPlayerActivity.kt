package com.heartlake.heart_lake

import android.app.Activity
import android.graphics.Color
import android.graphics.Typeface
import android.media.MediaPlayer
import android.net.Uri
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.MediaController
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.VideoView

class VideoPlayerActivity : Activity() {
    companion object {
        const val EXTRA_URL = "video_url"
        const val EXTRA_TITLE = "video_title"
    }

    private var videoView: VideoView? = null
    private var pausedPosition: Int = 0

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        window.statusBarColor = Color.parseColor("#060B14")
        window.navigationBarColor = Color.parseColor("#060B14")

        val url = intent.getStringExtra(EXTRA_URL)?.trim().orEmpty()
        val title = intent.getStringExtra(EXTRA_TITLE)?.trim().orEmpty().ifEmpty { "视频播放" }

        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.parseColor("#060B14"))
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        }

        val player = VideoView(this).apply {
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
                Gravity.CENTER
            )
        }
        videoView = player

        val spinner = ProgressBar(this).apply {
            isIndeterminate = true
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER
            )
        }

        val errorLabel = TextView(this).apply {
            text = "视频暂时无法播放，请检查网络后重试"
            setTextColor(Color.parseColor("#DCE8F8"))
            textSize = 15f
            gravity = Gravity.CENTER
            visibility = View.GONE
            setPadding(48, 24, 48, 24)
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.CENTER
            )
        }

        val density = resources.displayMetrics.density
        val topBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setBackgroundColor(Color.parseColor("#99060B14"))
            val hPad = (12 * density).toInt()
            val vPad = (14 * density).toInt()
            setPadding(hPad, vPad + (24 * density).toInt(), hPad, vPad)
            layoutParams = FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.TOP
            )
        }

        val closeBtn = ImageButton(this).apply {
            setImageResource(android.R.drawable.ic_menu_close_clear_cancel)
            setColorFilter(Color.WHITE)
            setBackgroundColor(Color.TRANSPARENT)
            contentDescription = "关闭"
            val size = (44 * density).toInt()
            layoutParams = LinearLayout.LayoutParams(size, size)
            setOnClickListener { finish() }
        }

        val titleView = TextView(this).apply {
            text = title
            setTextColor(Color.WHITE)
            textSize = 16f
            typeface = Typeface.DEFAULT_BOLD
            maxLines = 1
            layoutParams = LinearLayout.LayoutParams(
                0,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                1f
            ).apply {
                marginStart = (8 * density).toInt()
                marginEnd = (12 * density).toInt()
            }
        }

        topBar.addView(closeBtn)
        topBar.addView(titleView)

        root.addView(player)
        root.addView(spinner)
        root.addView(errorLabel)
        root.addView(topBar)
        setContentView(root)

        if (url.isEmpty()) {
            spinner.visibility = View.GONE
            errorLabel.text = "视频地址无效"
            errorLabel.visibility = View.VISIBLE
            return
        }

        val controller = MediaController(this)
        controller.setAnchorView(player)
        player.setMediaController(controller)

        player.setOnPreparedListener { mp ->
            spinner.visibility = View.GONE
            mp.isLooping = false
            mp.setOnInfoListener { _, what, _ ->
                if (what == MediaPlayer.MEDIA_INFO_BUFFERING_START) {
                    spinner.visibility = View.VISIBLE
                } else if (what == MediaPlayer.MEDIA_INFO_BUFFERING_END) {
                    spinner.visibility = View.GONE
                }
                false
            }
            if (pausedPosition > 0) {
                player.seekTo(pausedPosition)
            }
            player.start()
        }

        player.setOnErrorListener { _, _, _ ->
            spinner.visibility = View.GONE
            errorLabel.visibility = View.VISIBLE
            true
        }

        player.setVideoURI(Uri.parse(url))
    }

    override fun onPause() {
        super.onPause()
        videoView?.let {
            if (it.isPlaying) {
                pausedPosition = it.currentPosition
                it.pause()
            }
        }
    }

    override fun onDestroy() {
        videoView?.stopPlayback()
        videoView = null
        super.onDestroy()
    }
}
