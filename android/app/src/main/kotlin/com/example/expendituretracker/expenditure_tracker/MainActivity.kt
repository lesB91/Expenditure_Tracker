package com.example.expendituretracker.expenditure_tracker

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.provider.Telephony
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
	private val channelName = "com.expendituretracker/sms"
	private var methodChannel: MethodChannel? = null
	private var smsReceiver: BroadcastReceiver? = null

	override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
		super.configureFlutterEngine(flutterEngine)
		methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
		methodChannel?.setMethodCallHandler { call, result ->
			when (call.method) {
				"scanInbox" -> result.success(readInbox())
				"startListening" -> {
					startSmsListener()
					result.success(null)
				}
				else -> result.notImplemented()
			}
		}
	}

	private fun readInbox(): List<Map<String, Any?>> {
		val messages = mutableListOf<Map<String, Any?>>()
		val columns = arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE)
		contentResolver.query(
			Telephony.Sms.Inbox.CONTENT_URI,
			columns,
			null,
			null,
			"${Telephony.Sms.DATE} DESC"
		)?.use { cursor ->
			val addressColumn = cursor.getColumnIndexOrThrow(Telephony.Sms.ADDRESS)
			val bodyColumn = cursor.getColumnIndexOrThrow(Telephony.Sms.BODY)
			val dateColumn = cursor.getColumnIndexOrThrow(Telephony.Sms.DATE)
			while (cursor.moveToNext()) {
				messages.add(
					mapOf(
						"address" to cursor.getString(addressColumn),
						"body" to cursor.getString(bodyColumn),
						"date" to cursor.getLong(dateColumn)
					)
				)
			}
		}
		return messages
	}

	private fun startSmsListener() {
		if (smsReceiver != null) return
		val receiver = object : BroadcastReceiver() {
			override fun onReceive(context: Context?, intent: Intent?) {
				if (intent?.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
				val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent)
				if (parts.isEmpty()) return
				methodChannel?.invokeMethod(
					"incomingSms",
					mapOf(
						"address" to parts.first().originatingAddress,
						"body" to parts.joinToString(separator = "") { it.messageBody.orEmpty() },
						"date" to parts.first().timestampMillis
					)
				)
			}
		}
		val filter = IntentFilter(Telephony.Sms.Intents.SMS_RECEIVED_ACTION)
		if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
			registerReceiver(
				receiver,
				filter,
				"android.permission.BROADCAST_SMS",
				null,
				Context.RECEIVER_EXPORTED
			)
		} else {
			@Suppress("DEPRECATION")
			registerReceiver(receiver, filter, "android.permission.BROADCAST_SMS", null)
		}
		smsReceiver = receiver
	}

	override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
		smsReceiver?.let { unregisterReceiver(it) }
		smsReceiver = null
		methodChannel = null
		super.cleanUpFlutterEngine(flutterEngine)
	}
}
