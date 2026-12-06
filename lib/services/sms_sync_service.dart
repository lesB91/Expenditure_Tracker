import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/services.dart';

class SmsMessage {
  const SmsMessage({
    required this.address,
    required this.body,
    required this.date,
  });

  final String? address;
  final String? body;
  final int? date;

  factory SmsMessage.fromMap(Map<String, dynamic> map) => SmsMessage(
    address: map['address'] as String?,
    body: map['body'] as String?,
    date: map['date'] as int?,
  );
}

class SmsSyncService {
  static const _channel = MethodChannel('com.expendituretracker/sms');
  bool _listening = false;

  Future<bool> hasPermission() async => (await Permission.sms.status).isGranted;

  Future<bool> requestPermission() async =>
      (await Permission.sms.request()).isGranted;

  Future<void> listen(void Function(SmsMessage) onMessage) async {
    if (_listening) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'incomingSms') {
        onMessage(
          SmsMessage.fromMap(Map<String, dynamic>.from(call.arguments as Map)),
        );
      }
    });
    await _channel.invokeMethod<void>('startListening');
    _listening = true;
  }

  Future<List<SmsMessage>> scanInbox() async {
    final messages = await _channel.invokeListMethod<Map<dynamic, dynamic>>(
      'scanInbox',
    );
    return (messages ?? const [])
        .map(
          (message) => SmsMessage.fromMap(Map<String, dynamic>.from(message)),
        )
        .toList(growable: false);
  }
}
