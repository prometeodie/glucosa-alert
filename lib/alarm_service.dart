import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:notification_listener_service/notification_listener_service.dart';
import 'package:notification_listener_service/notification_event.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Clave para guardar si la vigilancia está encendida.
const String _keyWatchEnabled = 'watch_enabled';

/// ID de la notificación de alarma activa (con acción Desactivar).
const int alarmNotificationId = 1001;

/// Palabras que disparan la alarma en título o contenido de la notificación.
const List<String> _triggerWords = ['glucosa', 'baja'];

/// Llamada cuando el usuario pulsa la acción de la notificación con la app en segundo plano.
@pragma('vm:entry-point')
void onBackgroundNotificationResponse(NotificationResponse response) {
  if (response.id == alarmNotificationId ||
      response.actionId == 'DESACTIVAR_ALARMA') {
    FlutterRingtonePlayer().stop();
  }
}

class AlarmService {
  AlarmService._();
  static final AlarmService instance = AlarmService._();

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  StreamSubscription<ServiceNotificationEvent>? _notificationSubscription;
  bool _watchEnabled = false;
  bool _alarmPlaying = false;

  bool get watchEnabled => _watchEnabled;
  bool get alarmPlaying => _alarmPlaying;

  /// Inicializa notificaciones locales (canal y acción "Desactivar").
  static const AndroidNotificationChannel alarmChannel = AndroidNotificationChannel(
    'librelink_alarm_channel',
    'Alarma LibreLink',
    description: 'Notificación cuando suena la alarma por glucosa/baja',
    importance: Importance.max,
    playSound: false,
    enableVibration: true,
  );

  Future<void> init() async {
    const androidInit = AndroidInitializationSettings('@drawable/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);

    await _notifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationResponse,
      onDidReceiveBackgroundNotificationResponse: onBackgroundNotificationResponse,
    );

    final androidPlugin = _notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(alarmChannel);
    if (Platform.isAndroid) {
      await androidPlugin?.requestNotificationsPermission();
    }

    _watchEnabled = await _loadWatchEnabled();
    if (_watchEnabled) {
      await _startForegroundWatch();
      _startListening();
    }

    // Si el usuario abrió la app desde la notificación de alarma, silenciar.
    final launchDetails = await _notifications.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp == true) {
      stopAlarm();
    }
  }

  Future<bool> _loadWatchEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyWatchEnabled) ?? false;
  }

  Future<void> _saveWatchEnabled(bool value) async {
    _watchEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyWatchEnabled, value);
  }

  void _onNotificationResponse(NotificationResponse response) {
    if (response.id == alarmNotificationId ||
        response.actionId == 'DESACTIVAR_ALARMA') {
      stopAlarm();
    }
  }

  /// Devuelve si el permiso de acceso a notificaciones está concedido.
  Future<bool> isNotificationAccessGranted() async {
    return NotificationListenerService.isPermissionGranted();
  }

  /// Abre la pantalla para conceder acceso a notificaciones.
  Future<bool> requestNotificationAccess() async {
    return NotificationListenerService.requestPermission();
  }

  /// Activa la vigilancia: inicia servicio en primer plano y escucha notificaciones.
  Future<void> setWatchEnabled(bool enabled) async {
    if (_watchEnabled == enabled) return;
    await _saveWatchEnabled(enabled);

    if (enabled) {
      await _startForegroundWatch();
      _startListening();
    } else {
      _stopListening();
      await _stopForegroundWatch();
    }
  }

  Future<void> _startForegroundWatch() async {
    if (!Platform.isAndroid) return;
    try {
      const channel = MethodChannel('com.librelink.alarm/watch');
      await channel.invokeMethod<void>('startForegroundWatch');
    } catch (_) {}
  }

  Future<void> _stopForegroundWatch() async {
    if (!Platform.isAndroid) return;
    try {
      const channel = MethodChannel('com.librelink.alarm/watch');
      await channel.invokeMethod<void>('stopForegroundWatch');
    } catch (_) {}
  }

  void _startListening() {
    _notificationSubscription?.cancel();
    _notificationSubscription =
        NotificationListenerService.notificationsStream.listen(_onNotification);
  }

  void _stopListening() {
    _notificationSubscription?.cancel();
    _notificationSubscription = null;
  }

  void _onNotification(ServiceNotificationEvent event) {
    if (!_watchEnabled || event.hasRemoved == true) return;

    final title = (event.title ?? '').toLowerCase();
    final content = (event.content ?? '').toLowerCase();
    final text = '$title $content';

    final shouldTrigger =
        _triggerWords.any((word) => text.contains(word.toLowerCase()));

    if (shouldTrigger) {
      _triggerAlarm();
    }
  }

  void _triggerAlarm() {
    if (_alarmPlaying) return;
    _alarmPlaying = true;

    FlutterRingtonePlayer().play(
      android: AndroidSounds.alarm,
      looping: true,
      asAlarm: true,
      volume: 1.0,
    );

    _showAlarmNotification();
  }

  Future<void> _showAlarmNotification() async {
    const androidDetails = AndroidNotificationDetails(
      'librelink_alarm_channel',
      'Alarma LibreLink',
      channelDescription: 'Notificación cuando suena la alarma por glucosa/baja',
      importance: Importance.max,
      priority: Priority.max,
      fullScreenIntent: true,
      actions: <AndroidNotificationAction>[
        AndroidNotificationAction(
          'DESACTIVAR_ALARMA',
          'Desactivar alarma',
          cancelNotification: true,
          showsUserInterface: true,
        ),
      ],
    );

    const details = NotificationDetails(android: androidDetails);
    await _notifications.show(
      alarmNotificationId,
      'Alarma: glucosa/baja',
      'Toque "Desactivar alarma" para silenciar.',
      details,
    );
  }

  void stopAlarm() {
    if (!_alarmPlaying) return;
    _alarmPlaying = false;
    FlutterRingtonePlayer().stop();
    _notifications.cancel(alarmNotificationId);
  }
}
