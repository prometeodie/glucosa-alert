import 'dart:async';

import 'package:flutter/material.dart';
import 'alarm_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AlarmService.instance.init();
  runApp(const LibreLinkAlarmApp());
}

/// Widget overlay que muestra el popup grande de alarma.
class AlarmOverlay extends StatelessWidget {
  const AlarmOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black87,
      child: Container(
        width: double.infinity,
        height: double.infinity,
        color: Colors.red.shade900,
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.warning_rounded,
                size: 120,
                color: Colors.white,
              ),
              const SizedBox(height: 32),
              const Text(
                '🚨 ALERTA DE GLUCOSA 🚨',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              const Text(
                'Aviso de glucosa baja',
                style: TextStyle(
                  fontSize: 24,
                  color: Colors.white70,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 64),
              SizedBox(
                width: MediaQuery.of(context).size.width * 0.8,
                height: 80,
                child: FilledButton(
                  onPressed: () {
                    AlarmService.instance.stopAlarm();
                    Navigator.of(context, rootNavigator: true).pop();
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.red.shade900,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'DETENER ALARMA',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LibreLinkAlarmApp extends StatefulWidget {
  const LibreLinkAlarmApp({super.key});

  @override
  State<LibreLinkAlarmApp> createState() => _LibreLinkAlarmAppState();
}

class _LibreLinkAlarmAppState extends State<LibreLinkAlarmApp> {
  final AlarmService _alarm = AlarmService.instance;
  StreamSubscription<bool>? _alarmSubscription;
  bool _isDialogShowing = false;

  @override
  void initState() {
    super.initState();
    _alarmSubscription = _alarm.alarmStateStream.listen((isPlaying) {
      if (mounted) {
        if (isPlaying && !_isDialogShowing) {
          _showAlarmPopup();
        } else if (!isPlaying && _isDialogShowing) {
          Navigator.of(context, rootNavigator: true).pop();
          _isDialogShowing = false;
        }
      }
    });
  }

  void _showAlarmPopup() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isDialogShowing) {
        _isDialogShowing = true;
        showDialog(
          context: context,
          barrierDismissible: false,
          barrierColor: Colors.transparent,
          builder: (context) => const AlarmOverlay(),
        ).then((_) {
          if (mounted) {
            _isDialogShowing = false;
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _alarmSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LibreLink Alarma',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.red, brightness: Brightness.light),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.red, brightness: Brightness.dark),
        useMaterial3: true,
      ),
      home: const MainPage(),
    );
  }
}

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  final AlarmService _alarm = AlarmService.instance;
  bool _watchEnabled = false;
  bool _loading = true;
  bool _permissionGranted = false;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    setState(() => _loading = true);
    _watchEnabled = _alarm.watchEnabled;
    _permissionGranted = await _alarm.isNotificationAccessGranted();
    setState(() => _loading = false);
  }

  Future<void> _onSwitchChanged(bool value) async {
    if (!_permissionGranted && value) {
      final granted = await _alarm.requestNotificationAccess();
      if (!granted && mounted) {
        setState(() => _permissionGranted = false);
        _showSnackBar(
          'Se necesita acceso a notificaciones. Actívalo en Ajustes.',
        );
        return;
      }
      setState(() => _permissionGranted = true);
    }

    setState(() => _watchEnabled = value);
    await _alarm.setWatchEnabled(value);

    if (mounted) {
      _showSnackBar(
        value
            ? 'Vigilancia encendida. Sonará alarma si LibreLink avisa glucosa/baja.'
            : 'Vigilancia apagada.',
      );
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('LibreLink Alarma'),
        centerTitle: true,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Vigilar notificaciones de LibreLink',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Cuando una notificación de LibreLink contenga "glucosa" o "baja", sonará una alarma aunque el teléfono esté en silencio o no molestar.',
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  ListTile(
                    title: const Text('Encender / Apagar'),
                    subtitle: Text(
                      _watchEnabled ? 'Vigilancia activa' : 'Vigilancia desactivada',
                    ),
                    trailing: Switch(
                      value: _watchEnabled,
                      onChanged: _onSwitchChanged,
                    ),
                  ),
                  if (!_permissionGranted) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Para vigilar notificaciones hay que dar acceso en Ajustes. Al activar el interruptor se abrirá la pantalla de configuración.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.error,
                          ),
                    ),
                  ],
                  const Spacer(),
                  if (_alarm.alarmPlaying)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: FilledButton.icon(
                        onPressed: () => _alarm.stopAlarm(),
                        icon: const Icon(Icons.alarm_off),
                        label: const Text('Desactivar alarma'),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
