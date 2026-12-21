package com.haqfoundation.haq_app

import android.app.Activity
import android.app.Application
import android.os.Bundle
import android.view.MotionEvent
import android.view.View
import android.widget.ImageView
import android.widget.TextView
import com.hiennv.flutter_callkit_incoming.CallkitIncomingActivity
import com.hiennv.flutter_callkit_incoming.CallkitConstants
import com.hiennv.flutter_callkit_incoming.CallkitIncomingBroadcastReceiver
import com.hiennv.flutter_callkit_incoming.AppUtils
import com.hiennv.flutter_callkit_incoming.R as CallkitResources

class HaqApplication : Application(), Application.ActivityLifecycleCallbacks {
    private val configuredCalls = java.util.WeakHashMap<Activity, Boolean>()
    override fun onCreate() {
        super.onCreate()
        registerActivityLifecycleCallbacks(this)
    }

    override fun onActivityResumed(activity: Activity) {
        if (activity !is CallkitIncomingActivity || configuredCalls.containsKey(activity)) return
        val logo = activity.findViewById<ImageView>(CallkitResources.id.ivLogo) ?: return
        configuredCalls[activity] = true
        logo.visibility = View.GONE
        activity.findViewById<ImageView>(CallkitResources.id.ivAvatar)?.apply {
            layoutParams = layoutParams.apply {
                width = activity.dp(112)
                height = activity.dp(112)
            }
            setImageResource(R.mipmap.ic_launcher)
            visibility = View.VISIBLE
        }
        activity.findViewById<View>(CallkitResources.id.ivAcceptCall)?.setOnClickListener {
            val data = activity.intent.getBundleExtra(CallkitConstants.EXTRA_CALLKIT_INCOMING_DATA)
            val launch = AppUtils.getAppIntent(activity, CallkitConstants.ACTION_CALL_ACCEPT, data)
                ?: return@setOnClickListener
            val accepted = CallkitIncomingBroadcastReceiver.getIntent(activity, CallkitConstants.ACTION_CALL_ACCEPT, data)
            accepted.addFlags(android.content.Intent.FLAG_RECEIVER_FOREGROUND)
            activity.sendBroadcast(accepted)
            activity.startActivity(launch)
            activity.finish()
        }
        configureSwipe(activity, CallkitResources.id.ivAcceptCall, CallkitResources.id.tvAccept, "اسحب للأعلى للرد")
        configureSwipe(activity, CallkitResources.id.ivDeclineCall, CallkitResources.id.tvDecline, "اسحب للأعلى للرفض")
    }

    private fun configureSwipe(activity: Activity, buttonId: Int, labelId: Int, hint: String) {
        val button = activity.findViewById<View>(buttonId)
        val label = activity.findViewById<TextView>(labelId)
        label.text = "↑  $hint"
        label.textSize = 13f
        button.contentDescription = hint
        val travel = activity.dp(56).toFloat()
        var origin = 0f
        button.setOnTouchListener { view, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    view.animate().cancel()
                    origin = event.rawY
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    view.translationY = (event.rawY - origin).coerceIn(-travel * 1.4f, 0f)
                    true
                }
                MotionEvent.ACTION_UP -> {
                    val completed = origin - event.rawY >= travel
                    view.animate().translationY(0f).setDuration(160).start()
                    if (completed) view.performClick()
                    true
                }
                MotionEvent.ACTION_CANCEL -> {
                    view.animate().translationY(0f).setDuration(160).start()
                    true
                }
                else -> false
            }
        }
        val arrowPulse = android.animation.ObjectAnimator.ofFloat(label, View.ALPHA, 0.55f, 1f).apply {
            duration = 850
            repeatCount = android.animation.ValueAnimator.INFINITE
            repeatMode = android.animation.ValueAnimator.REVERSE
        }
        label.addOnAttachStateChangeListener(object : View.OnAttachStateChangeListener {
            override fun onViewAttachedToWindow(view: View) { arrowPulse.start() }
            override fun onViewDetachedFromWindow(view: View) { arrowPulse.cancel() }
        })
        if (label.isAttachedToWindow) arrowPulse.start()
    }

    private fun Activity.dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    override fun onActivityStarted(activity: Activity) {}
    override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) {}
    override fun onActivityPaused(activity: Activity) {}
    override fun onActivityStopped(activity: Activity) {}
    override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) {}
    override fun onActivityDestroyed(activity: Activity) {}
}
