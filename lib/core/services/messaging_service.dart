import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../constants/app_constants.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('Background FCM message received: ${message.messageId}');
}

class MessagingService {
  static final MessagingService _defaultInstance = MessagingService._internal(
    messaging: FirebaseMessaging.instance,
    firestore: FirebaseFirestore.instance,
  );

  factory MessagingService({
    FirebaseMessaging? messaging,
    FirebaseFirestore? firestore,
  }) {
    if (messaging == null && firestore == null) {
      return _defaultInstance;
    }
    return MessagingService._internal(
      messaging: messaging ?? FirebaseMessaging.instance,
      firestore: firestore ?? FirebaseFirestore.instance,
    );
  }

  MessagingService._internal({
    required FirebaseMessaging messaging,
    required FirebaseFirestore firestore,
  })  : _messaging = messaging,
        _firestore = firestore;

  final FirebaseMessaging _messaging;
  final FirebaseFirestore _firestore;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    await _localNotifications.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        debugPrint('Notification tapped: ${response.payload}');
      },
    );

    const androidChannel = AndroidNotificationChannel(
      AppConstants.fcmChannelId,
      AppConstants.fcmChannelName,
      description: 'Real-time alerts for visit requests, bills, and payments',
      importance: Importance.high,
    );
    final androidImpl = _localNotifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.createNotificationChannel(androidChannel);
    await androidImpl?.requestNotificationsPermission();

    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      final notification = message.notification;
      if (notification != null) {
        showLocalNotification(
          title: notification.title ?? AppConstants.appName,
          body: notification.body ?? '',
          payload: message.data.toString(),
        );
      }
    });

    _initialized = true;
  }

  Future<void> showLocalNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_initialized) {
      await initialize();
    }
    const androidDetails = AndroidNotificationDetails(
      AppConstants.fcmChannelId,
      AppConstants.fcmChannelName,
      channelDescription:
          'Real-time alerts for visit requests, bills, and payments',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );
    const darwinDetails = DarwinNotificationDetails();
    const details = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
    );

    await _localNotifications.show(
      id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title: title,
      body: body,
      notificationDetails: details,
      payload: payload,
    );
  }

  Future<void> syncUserPushRegistration({
    required String uid,
    String? propertyId,
    required bool isOwner,
    List<String> existingTokens = const [],
  }) async {
    try {
      final token = await _messaging.getToken();
      if (token != null &&
          token.isNotEmpty &&
          !existingTokens.contains(token)) {
        await _firestore.collection(AppConstants.usersCollection).doc(uid).set(
          {
            'fcm_tokens': FieldValue.arrayUnion([token]),
            'updated_at': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      }

      if (isOwner) {
        await _messaging.subscribeToTopic('owner_$uid');
      } else {
        await _messaging.subscribeToTopic('tenant_$uid');
        if (propertyId != null && propertyId.isNotEmpty) {
          await _messaging.subscribeToTopic('property_${propertyId}_tenants');
        }
      }
    } catch (e) {
      debugPrint('FCM registration warning: $e');
    }
  }

  Future<void> queueNotification({
    String? targetUid,
    String? targetTopic,
    required String title,
    required String body,
    Map<String, String> data = const {},
  }) async {
    await _firestore.collection(AppConstants.notificationsQueueCollection).add({
      'target_uid': targetUid,
      'target_topic': targetTopic,
      'title': title,
      'body': body,
      'data': data,
      'created_at': FieldValue.serverTimestamp(),
    });
  }
}