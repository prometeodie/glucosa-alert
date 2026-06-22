import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:notification_listener_service/notification_listener_service.dart';
import 'package:notification_listener_service/notification_event.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Clave para guardar si la vigilancia est? encendida.
const String _keyWatchEnabled = 'watch_enabled';

/// ID de la notificaci?n de alarma activa (con acci?n Desactivar).
const int alarmNotificationId = 1001;

/// Palabras que disparan sin ambigüedad (no incluye "baja"/"bajo"/"low"/"high"/"alta" sueltos:
/// esos solo cuentan si hay contexto de glucosa, para no sonar con "dar de baja", "versión baja", etc.).
const List<String> _triggerWords = [
  'hipoglucemia',
  'hipogluc',
  'hypo',
  'hypogly',
  'alert',
  'alarma',
  'urgente',
  'riesgo',
  '↓',
  '↑',
  'below',
  'above',
  'por debajo',
  'fuera de rango',
  'out of range',
];

/// Señales de que el texto habla de glucosa / sensor (necesario si solo aparece "baja", "low", etc.).
bool _hasGlucoseContext(String text) {
  const markers = <String>[
    'glucosa',
    'glucose',
    'mg/dl',
    'mmol',
    'sensor',
    'libre',
    'freestyle',
    'lectura',
    'reading',
    'cgm',
    'glúc',
    'gluc',
  ];
  return markers.any(text.contains);
}

/// "baja", "bajo", "low", "high", "alta" como palabra completa, solo si hay contexto de glucosa
/// o ya encaja una frase de alerta (evita falsos positivos).
bool _lowHighWordsWithGlucoseContext(String text) {
  final hasLowHighWord = RegExp(
    r'\b(baja|bajo|low|high|alta)\b',
    caseSensitive: false,
  ).hasMatch(text);
  if (!hasLowHighWord) return false;
  return _hasGlucoseContext(text);
}

/// Frases típicas de alerta de glucosa (incluye "glucosa baja" sin exigir otra comprobación).
bool _hasGlucoseAlertPhrase(String text) {
  const phrases = <String>[
    // Texto literal de LibreLinkUp / Libre
    'alarma de glucosa baja',
    'alerta de glucosa baja',
    'baja',
    'alarma',
    'alerta',
    'glucosa baja',
    'glucosa bajo',
    'baja glucosa',
    'glucose low',
    'low glucose',
    'lectura baja',
    'valor bajo',
    'under your',
    'glucosa-baja',
    'glucosa - baja',
  ];
  return phrases.any(text.contains);
}

/// Package names y variantes de apps LibreLink/LibreLinkUp (diferentes regiones e idiomas).
/// Incluye LibreLinkUp, Libre by Abbott, FreeStyle LibreLink y variantes.
const List<String> _libreAppPackages = [
  'org.nativescript.LibreLinkUp',  // LibreLinkUp oficial
  'org.nativescript.librelinkup',
  'com.abbott.adc.freestyle.libre',  // Libre by Abbott (us, eu, uk, etc.)
  'com.freestylelibre.app',  // FreeStyle LibreLink (us, eu, etc.)
  'com.abbott.freestyle',
  'com.librelink.',
  'com.librelinkup.',
];

/// Nombres de app que pueden aparecer en t?tulo/contenido (por si packageName no viene).
const List<String> _libreAppNames = [
  'librelinkup',
  'libre link up',
  'libre linkup',
  'librelink',
  'libre link',
  'freestyle libre',
  'libre by abbott',
  'libre enlaza',  // Nombre en algunos pa?ses hispanos
];

/// Llamada cuando el usuario pulsa "Detener alarma" con la app en segundo plano.
@pragma('vm:entry-point')
void onBackgroundNotificationResponse(NotificationResponse response) {
  if (response.id == alarmNotificationId ||
      response.actionId == 'DESACTIVAR_ALARMA') {
    FlutterRingtonePlayer().stop();
    try {
      AlarmService.instance.stopAlarm();
    } catch (_) {}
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
  
  /// Stream para notificar cuando la alarma empieza o se detiene.
  final _alarmStateController = StreamController<bool>.broadcast();
  Stream<bool> get alarmStateStream => _alarmStateController.stream;

  bool get watchEnabled => _watchEnabled;
  bool get alarmPlaying => _alarmPlaying;

  /// Inicializa notificaciones locales (canal y acci?n "Desactivar").
  static const AndroidNotificationChannel alarmChannel = AndroidNotificationChannel(
    'librelink_alarm_channel',
    'Alarma LibreLink',
    description: 'Notificaci?n cuando suena la alarma por glucosa/baja',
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

    // Si el usuario abri? la app desde la notificaci?n de alarma, silenciar.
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

  /// Devuelve si el permiso de acceso a notificaciones est? concedido.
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

  /// Comprueba si la notificaci?n proviene de LibreLink/LibreLinkUp.
  /// Basado en el c?digo Java que funciona: solo verifica si contiene "libre".
  bool _isFromLibreApp(ServiceNotificationEvent event) {
    final package = (event.packageName ?? '').toLowerCase();
    final title = (event.title ?? '').toLowerCase();
    final content = (event.content ?? '').toLowerCase();
    final text = '$title $content';

    // Log para debug
    if (kDebugMode) {
      debugPrint('?? Notificaci?n recibida:');
      debugPrint('   Package: $package');
      debugPrint('   T?tulo: $title');
      debugPrint('   Contenido: $content');
    }

    // Si no hay packageName, aceptar todas (por si el plugin no lo env?a)
    if (package.isEmpty) {
      if (kDebugMode) {
        debugPrint('   ? Aceptada: sin packageName');
      }
      return true;
    }

    // Verificaci?n simple como en el c?digo Java: si contiene "libre"
    if (package.contains('libre')) {
      if (kDebugMode) {
        debugPrint('   ? Aceptada: package contiene "libre"');
      }
      return true;
    }

    // Tambi?n verificar por nombre de app en t?tulo/contenido
    if (_libreAppNames.any((name) => text.contains(name))) {
      if (kDebugMode) {
        debugPrint('   ? Aceptada: contiene nombre de app Libre');
      }
      return true;
    }

    // Verificar por package names conocidos
    if (_libreAppPackages.any((p) => package.contains(p.toLowerCase()))) {
      if (kDebugMode) {
        debugPrint('   ? Aceptada: package conocido');
      }
      return true;
    }

    if (kDebugMode) {
      debugPrint('   ? Rechazada: no es app Libre');
    }
    return false;
  }

  void _onNotification(ServiceNotificationEvent event) {
    if (kDebugMode) {
      debugPrint('???????????????????????????????????????');
      debugPrint('?? NOTIFICACI?N RECIBIDA');
      debugPrint('???????????????????????????????????????');
    }
    
    if (!_watchEnabled) {
      if (kDebugMode) {
        debugPrint('?? Vigilancia desactivada, ignorando notificaci?n');
      }
      return;
    }

    if (event.hasRemoved == true) {
      if (kDebugMode) {
        debugPrint('?? Notificaci?n removida, ignorando');
      }
      return;
    }

    // Ignorar notificaciones de nuestra propia app (evita que "Vigilando LibreLink" dispare la alarma)
    final packageName = (event.packageName ?? '').toLowerCase();
    if (packageName.contains('com.librelink.alarm') || packageName == 'com.librelink.librelink_alarm') {
      if (kDebugMode) {
        debugPrint('?? Ignorando: es notificaci?n de esta app');
      }
      return;
    }

    final title = (event.title ?? '').toLowerCase();
    final content = (event.content ?? '').toLowerCase();
    final text = '$title $content';

    // Frases completas, palabras fuertes, o baja/low/... solo con contexto de glucosa
    final hasTriggerWords = _hasGlucoseAlertPhrase(text) ||
        _lowHighWordsWithGlucoseContext(text) ||
        _triggerWords.any((word) => text.contains(word.toLowerCase()));
    
    // Verificar si es de app Libre
    final isFromLibre = _isFromLibreApp(event);

    if (kDebugMode) {
      debugPrint('?? An?lisis:');
      debugPrint('   Tiene palabras clave: $hasTriggerWords');
      debugPrint('   Es de app Libre: $isFromLibre');
    }

    // Disparar alarma si tiene palabras clave Y:
    // 1. Es de app Libre, O
    // 2. No hay packageName (por si el plugin no lo env?a), O
    // 3. El package contiene "libre" o "glucosa" (muy permisivo para no perder alertas), O
    // 4. El texto contiene "libre" o "librelink" (por si el nombre de la app est? en el texto)
    final shouldTrigger = hasTriggerWords && 
        (isFromLibre || 
         packageName.isEmpty || 
         packageName.contains('libre') || 
         packageName.contains('glucosa') ||
         text.contains('libre') ||
         text.contains('librelink'));

    if (shouldTrigger) {
      if (kDebugMode) {
        debugPrint('?? ?ALARMA DISPARADA!');
      }
      _triggerAlarm();
    } else {
      if (kDebugMode) {
        if (!hasTriggerWords) {
          debugPrint('   ? No contiene palabras clave (glucosa/baja/low/high)');
        }
        if (!isFromLibre && (event.packageName ?? '').isNotEmpty) {
          debugPrint('   ? No es de app Libre');
        }
      }
    }
  }

  /// Ruta del audio personalizado ("Aviso de glucosa baja").
  /// Coloca tu archivo en assets/sounds/alarma_glucosa.mp3
  static const String _customAlarmAsset = 'assets/sounds/alarma_glucosa.mp3';

  void _triggerAlarm() {
    if (_alarmPlaying) return;
    _alarmPlaying = true;
    _alarmStateController.add(true);

    // Pantalla encendida / visible con candado (si la actividad ya está o se abre por la notificación)
    if (Platform.isAndroid) {
      try {
        const wakeChannel = MethodChannel('com.librelink.alarm/watch');
        wakeChannel.invokeMethod<void>('wakeScreenForAlarm');
      } catch (_) {}
    }

    // Pequeño retraso: evita competir con el sonido de la notificación oficial de
    // LibreLinkUp (mismo instante); no "se cancelan", pero el sistema puede atenuar
    // un stream si arrancan a la vez. Así nuestra alarma suena justo después.
    Future<void>.delayed(const Duration(milliseconds: 450), () async {
      if (!_alarmPlaying) return;
      await _playAlarmSound();
    });

    _showAlarmNotification();
  }

  Future<void> _playAlarmSound() async {
    try {
      await FlutterRingtonePlayer().play(
        fromAsset: _customAlarmAsset,
        looping: true,
        asAlarm: true,
        volume: 1.0,
        ios: IosSounds.alarm,
      );
    } catch (_) {
      try {
        await FlutterRingtonePlayer().play(
          android: AndroidSounds.alarm,
          ios: IosSounds.alarm,
          looping: true,
          asAlarm: true,
          volume: 1.0,
        );
      } catch (_) {}
    }
  }

  Future<void> _showAlarmNotification() async {
    const androidDetails = AndroidNotificationDetails(
      'librelink_alarm_channel',
      'Alarma LibreLink',
      channelDescription: 'Notificaci?n cuando suena la alarma por glucosa/baja',
      importance: Importance.max,
      priority: Priority.max,
      fullScreenIntent: true,
      actions: <AndroidNotificationAction>[
        AndroidNotificationAction(
          'DESACTIVAR_ALARMA',
          'Detener alarma',
          cancelNotification: true,
          showsUserInterface: true,
        ),
      ],
    );

    const details = NotificationDetails(android: androidDetails);
    await _notifications.show(
      alarmNotificationId,
      'Alarma: glucosa/baja',
      'Toque "Detener alarma" para silenciar. La vigilancia sigue activa.',
      details,
    );
  }

  void stopAlarm() {
    if (!_alarmPlaying) return;
    _alarmPlaying = false;
    _alarmStateController.add(false);
    FlutterRingtonePlayer().stop();
    _notifications.cancel(alarmNotificationId);
  }
  
  void dispose() {
    _alarmStateController.close();
    _notificationSubscription?.cancel();
  }
}
