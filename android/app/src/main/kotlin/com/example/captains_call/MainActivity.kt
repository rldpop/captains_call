package com.example.captains_call

import android.app.AlertDialog
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Yes/no and OK popups drawn by Android itself (lib/native_dialog.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "captains_call/dialog")
            .setMethodCallHandler { call, result ->
                if (call.method == "show") showNativeDialog(call, result) else result.notImplemented()
            }
    }

    private fun showNativeDialog(call: MethodCall, result: MethodChannel.Result) {
        val dark = call.argument<Boolean>("dark") ?: false
        val destructive = call.argument<Boolean>("destructive") ?: false
        val theme = if (dark) android.R.style.Theme_DeviceDefault_Dialog_Alert
        else android.R.style.Theme_DeviceDefault_Light_Dialog_Alert
        var answered = false
        fun answer(value: Boolean) {
            if (!answered) {
                answered = true
                result.success(value)
            }
        }

        val builder = AlertDialog.Builder(this, theme).setTitle(call.argument<String>("title"))
        call.argument<String>("message")?.let { builder.setMessage(it) }
        builder.setPositiveButton(call.argument<String>("confirm")) { _, _ -> answer(true) }
        call.argument<String>("cancel")?.let { builder.setNegativeButton(it) { _, _ -> answer(false) } }
        // Back or a tap outside: the click listeners run before this, so it only answers when nothing was tapped.
        builder.setOnDismissListener { answer(false) }
        val dialog = builder.create()
        if (destructive) {
            dialog.setOnShowListener {
                dialog.getButton(AlertDialog.BUTTON_POSITIVE)?.setTextColor(0xFFD32F2F.toInt())
            }
        }
        dialog.show()
    }
}
