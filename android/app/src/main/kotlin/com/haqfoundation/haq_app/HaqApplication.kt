package com.haqfoundation.haq_app

import android.app.Activity
import android.app.Application
import android.os.Bundle
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.widget.ImageView
import android.widget.TextView
import com.hiennv.flutter_callkit_incoming.CallkitIncomingActivity
import com.hiennv.flutter_callkit_incoming.CallkitConstants
import com.hiennv.flutter_callkit_incoming.CallkitNotificationService
import com.hiennv.flutter_callkit_incoming.TransparentActivity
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
            if (data == null) return@setOnClickListener
            val action = CallkitConstants.ACTION_CALL_ACCEPT
            CallkitNotificationService.startServiceWithAction(activity, action, data)
            activity.startActivity(TransparentActivity.getIntent(activity, action, data))
            activity.finish()
        }
        configureCallAction(activity, CallkitResources.id.ivAcceptCall, CallkitResources.id.tvAccept, "الرد")
        configureCallAction(activity, CallkitResources.id.ivDeclineCall, CallkitResources.id.tvDecline, "رفض")
    }

    private fun configureCallAction(activity: Activity, buttonId: Int, labelId: Int, title: String) {
        val button = activity.findViewById<View>(buttonId)
        val label = activity.findViewById<TextView>(labelId)
        label.text = title
        label.textSize = 16f
        button.contentDescription = title
        val travel = activity.dp(56).toFloat()
        val touchSlop = ViewConfiguration.get(activity).scaledTouchSlop
        var origin = 0f
        var originX = 0f
        var dragged = false
        button.setOnTouchListener { view, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    view.animate().cancel()
                    origin = event.rawY
                    originX = event.rawX
                    dragged = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    dragged = dragged || kotlin.math.abs(event.rawY - origin) > touchSlop ||
                        kotlin.math.abs(event.rawX - originX) > touchSlop
                    view.translationY = (event.rawY - origin).coerceIn(-travel * 1.4f, 0f)
                    true
                }
                MotionEvent.ACTION_UP -> {
                    val tapped = !dragged && kotlin.math.abs(event.rawY - origin) <= touchSlop &&
                        kotlin.math.abs(event.rawX - originX) <= touchSlop
                    val completed = tapped || origin - event.rawY >= travel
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
    }

    private fun Activity.dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    override fun onActivityStarted(activity: Activity) {}
    override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) {}
    override fun onActivityPaused(activity: Activity) {}
    override fun onActivityStopped(activity: Activity) {}
    override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) {}
    override fun onActivityDestroyed(activity: Activity) {}
}
