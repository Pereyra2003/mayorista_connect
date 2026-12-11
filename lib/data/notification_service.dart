import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../core/services/platform_gateways.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint('Mensaje en background recibido: ${message.messageId}');
}

class NotificationService implements PushNotificationGateway {
  static final NotificationService instance = NotificationService._init();
  NotificationService._init();

  final FlutterLocalNotificationsPlugin _localNotifications =
  FlutterLocalNotificationsPlugin();

  @override
  Future<void> initialize() async {
    const AndroidInitializationSettings androidSettings =
    AndroidInitializationSettings('@mipmap/ic_launcher');
    const InitializationSettings initSettings =
    InitializationSettings(android: androidSettings);

    // En v23+ 'settings' debe ir como parámetro nombrado
    await _localNotifications.initialize(settings: initSettings);

    // Solicitar permiso POST_NOTIFICATIONS en Android 13+
    await _localNotifications
        .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    try {
      if (!kIsWeb) {
        await Firebase.initializeApp();
        final messaging = FirebaseMessaging.instance;

        await messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );

        FirebaseMessaging.onBackgroundMessage(
            _firebaseMessagingBackgroundHandler);

        // ignore: deprecated_member_use
        final token = await messaging.getToken();
        debugPrint('FCM Token del dispositivo: $token');

        FirebaseMessaging.onMessage.listen((RemoteMessage message) {
          if (message.notification != null) {
            mostrarNotificacion(
              message.notification!.title ?? 'Alerta',
              message.notification!.body ?? '',
            );
          }
        });
      }
    } catch (e) {
      debugPrint(
          'Modo fallback activo: Firebase no configurado completamente ($e)');
    }
  }

  @override
  Future<void> mostrarNotificacion(String title, String body) async {
    const AndroidNotificationDetails androidDetails =
    AndroidNotificationDetails(
      'canal_pedidos_mayorista',
      'Pedidos y Entregas',
      channelDescription: 'Sincronización, Aprobaciones y Despachos',
      importance: Importance.max,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );
    const NotificationDetails platformDetails =
    NotificationDetails(android: androidDetails);

    // En v23+ id, title y body van como parámetros nombrados
    await _localNotifications.show(
      id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title: title,
      body: body,
      notificationDetails: platformDetails,
    );
  }

  @override
  Future<void> subscribeToRoleTopic(String rol) async {
    if (kIsWeb) return;
    try {
      final String topic =
      rol.replaceAll(RegExp(r'\s+|-|/'), '_').toLowerCase();
      await FirebaseMessaging.instance.subscribeToTopic(topic);
      debugPrint('Suscrito a notificaciones para el rol: $topic');
    } catch (e) {
      debugPrint('Error al suscribir al topic: $e');
    }
  }
}