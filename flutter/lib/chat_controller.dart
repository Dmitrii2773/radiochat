import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:characters/characters.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    hide Message;
import 'package:http/http.dart' as http;
import 'package:network_info_plus/network_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_controller_contract.dart';
import 'chat_protocol.dart';
import 'l10n/l10n.dart';
import 'push_service.dart';

export 'message_store.dart';
export 'chat_connection.dart';

/// Бизнес-логика радиочата: соединение, список сообщений, уведомления,
/// звук, Wi-Fi опрос и сверка эха.
///
/// UI (экраны дизайнов через [ChatHome] и [ChatScreenBase]) отвечает
/// только за отрисовку; состояние можно тестировать и переиспользовать.
class ChatController extends ChangeNotifier implements ChatControllerContract {
  ChatController({
    http.Client? httpClient,
    ChatSocket Function()? socketFactory,
    FlutterLocalNotificationsPlugin? notifications,
    AudioPlayer? notificationPlayer,
    this.esp32Address = '192.168.4.1',
    this.handshakeTimeout = const Duration(seconds: 8),
    this.closeTimeout = const Duration(seconds: 8),
    this.cancelTimeout = const Duration(seconds: 2),
    // Держать в синхроне с MessageStore.echoTimeout: BCL до 30 с + backoff до 1,5 с + шаг опроса
    // ~0,1 с ≈ 31,6 с; 38,5 с — с запасом ~7 с. Эхо — при старте первого блока, его передача в путь
    // до эха не входит.
    this.echoTimeout = const Duration(milliseconds: 38500),
    this.maxMessages = 500,
    this.maxPendingEcho = 16,
    this.maxMessageLength = 75,
    this.maxNameLength = 7,
    this.notificationAsset = '73g_assets/sounds/notify.mp3',
    this.notificationChannelId = 'chat_messages',
    this.silentNotificationChannelId = 'chat_messages_silent',
    this.messageNotificationId = 1001,
    this.soundPrefKey = 'sound_enabled',
  })  : _httpClient = httpClient ?? http.Client(),
        _socketFactory = socketFactory,
        _notifications = notifications ?? FlutterLocalNotificationsPlugin(),
        _notificationPlayer = notificationPlayer ?? AudioPlayer();

  // ---------------- Config ----------------
  final String esp32Address;
  final Duration handshakeTimeout;
  final Duration closeTimeout;
  final Duration cancelTimeout;
  final Duration echoTimeout;
  final int maxMessages;
  final int maxPendingEcho;
  @override
  final int maxMessageLength;
  @override
  final int maxNameLength;
  final String notificationAsset;
  final String notificationChannelId;
  final String silentNotificationChannelId;
  final int messageNotificationId;
  final String soundPrefKey;

  // ---------------- Subsystems ----------------
  final http.Client _httpClient;
  final ChatSocket Function()? _socketFactory;
  late final ChatConnection _connection;
  late final MessageStore _store;
  final FlutterLocalNotificationsPlugin _notifications;
  final AudioPlayer _notificationPlayer;

  SharedPreferences? _prefs;

  // ---------------- State ----------------
  String _myName = 'User';
  bool _soundEnabled = true;
  bool _notificationsReady = false;
  bool _notificationsDenied = false;
  bool _isForeground = true;
  // Каждое уведомление о сообщении — со своим id, иначе новое
  // затирает предыдущее в шторке и видно только последнее.
  int _nextMessageNotificationId = 0;
  // Имя сети хранится состоянием, а не локализованной строкой: иначе
  // после смены языка сравнение со строкой новой локали не срабатывает
  // и имя не обновляется.
  _WifiNameState _wifiNameState = _WifiNameState.notConnected;
  String _wifiSsid = '';
  bool _showNetworkHint = false;
  String _deviceIp = '';
  bool _isConnectAttemptRunning = false;

  /// Канал занят: плата отклонила отправку (BCL). Снимается сам через
  /// [_channelBusyHold] после последнего уведомления платы.
  bool _channelBusy = false;
  Timer? _channelBusyTimer;
  static const _channelBusyHold = Duration(seconds: 10);

  Timer? _connectionTimer;
  final PollBackoff _pollBackoff = PollBackoff();

  bool _disposed = false;

  /// Колбэк, который вызывается при появлении нового сообщения в списке.
  /// UI использует его, чтобы прокрутить список вниз.
  @override
  VoidCallback? onMessageAdded;

  /// Колбэк для отображения всплывающих уведомлений (SnackBar) в UI.
  @override
  void Function(String message)? onSnackBar;

  // ---------------- Public getters ----------------
  @override
  ConnectionStatus get connectionStatus => _connection.status;
  @override
  String get connectionError => _connection.lastError;
  @override
  bool get isConnected => _connection.isConnected;
  @override
  bool get isConnecting => _connection.isConnecting || _isConnectAttemptRunning;
  @override
  bool get isBusy => _connection.isBusy || _isConnectAttemptRunning;

  @override
  UnmodifiableListView<Message> get messages => _store.messages;
  bool get hasPendingEcho => _store.hasPendingEcho;

  /// Канал занят (плата отклонила отправку): полоса канала показывает
  /// «КАНАЛ ЗАНЯТ» («Эфир», «Рация») или «Канал занят» («Классика»,
  /// «Минимал»). Кнопка отправки при этом активна; отправка отклоняется
  /// guard'ом в приложении. Флаг снимается досрочно при разрыве
  /// соединения и при выключении BCL.
  @override
  bool get channelBusy => _channelBusy;

  @override
  String get myName => _myName;
  @override
  bool get soundEnabled => _soundEnabled;
  @override
  String get currentWifiName => switch (_wifiNameState) {
        _WifiNameState.notConnected => AppLocale.strings.notConnected,
        _WifiNameState.ssid => _wifiSsid,
        _WifiNameState.deviceNetwork => AppLocale.strings.deviceNetwork,
        _WifiNameState.wifiError => AppLocale.strings.wifiError,
      };
  @override
  String get deviceIp => _deviceIp;
  @override
  String get networkHint =>
      _showNetworkHint ? AppLocale.strings.connectWifiHint : '';
  @override
  bool get notificationsDenied => _notificationsDenied;

  // ---------------- Internal platform channels ----------------
  static const MethodChannel _networkChannel = MethodChannel('esp32/network');

  // ---------------- Init / dispose ----------------

  @override
  Future<void> init() async {
    _store = MessageStore(
      maxMessages: maxMessages,
      maxPendingEcho: maxPendingEcho,
      echoTimeout: echoTimeout,
    );

    _connection = ChatConnection(
      socketFactory:
          _socketFactory ?? () => WebSocketChatSocket('ws://$esp32Address:81'),
      handshakeTimeout: handshakeTimeout,
      closeTimeout: closeTimeout,
      cancelTimeout: cancelTimeout,
    )
      ..onFrame = _onFrame
      ..onChanged = _onConnectionChanged
      ..onConnected = _onConnectionEstablished
      ..onDisconnected = _onConnectionClosed;

    await _initPreferences();
    await _initNotifications();

    // Первый опрос — после того, как виджет подпишется на уведомления.
    scheduleMicrotask(_startConnectionMonitoring);
  }

  /// Общая асинхронная очистка для [exit] и [dispose]: выполняется один раз,
  /// повторный вызов ждёт ту же Future, а не запускает параллельную цепочку.
  Future<void>? _shutdown;

  Future<void> _stopMonitoringAndDisconnect() {
    return _shutdown ??= () async {
      _connectionTimer?.cancel();
      _connectionTimer = null;
      await _connection.disconnect();
    }();
  }

  @override
  void dispose() {
    _disposed = true;
    _channelBusyTimer?.cancel();
    _channelBusyTimer = null;
    _connection
      ..onFrame = null
      ..onChanged = null
      ..onConnected = null
      ..onDisconnected = null;
    _notificationPlayer.dispose();
    _httpClient.close();
    // Платформенные вызовы идут последовательно: одновременные disconnect/unbind/
    // stopService гонялись с цепочкой closeApp из exit()
    unawaited(_stopMonitoringAndDisconnect().then((_) async {
      if (_exitedViaPlatform) return;
      await _stopForegroundService();
      await _unbindWifi();
    }));
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _setSnack(String message) {
    onSnackBar?.call(message);
  }

  // ---------------- Preferences ----------------

  Future<void> _initPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;

    _soundEnabled = prefs.getBool(soundPrefKey) ?? true;

    final savedName = prefs.getString('user_name');
    if (savedName != null && savedName.isNotEmpty) {
      _myName = savedName;
    } else {
      // «User» + до 3 цифр = не больше 7 символов (maxNameLength)
      _myName = 'User${DateTime.now().millisecondsSinceEpoch % 1000}';
      await prefs.setString('user_name', _myName);
    }
    _notify();
  }

  // ---------------- Notifications ----------------

  Future<void> _initNotifications() async {
    try {
      final settings = InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
        linux: LinuxInitializationSettings(
          defaultActionName: AppLocale.strings.openAction,
          defaultSuppressSound: true,
        ),
      );
      final initialized = await _notifications.initialize(settings);

      if (Platform.isAndroid) {
        final androidPlugin =
            _notifications.resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        final granted = await androidPlugin?.requestNotificationsPermission();
        _notificationsDenied = granted == false;

        final updatesChannel = AndroidNotificationChannel(
          'app_updates',
          AppLocale.strings.appUpdates,
          description: AppLocale.strings.appUpdatesDescription,
          importance: Importance.high,
        );
        await androidPlugin?.createNotificationChannel(updatesChannel);

        // Каналы сообщений создаём сразу: при показе стоит
        // channelAction.update (обновлять название при смене языка),
        // а update не создаёт канал, если его ещё нет, — Android
        // молча выбрасывал уведомление, и канала не появлялось.
        // Звук канала выключен: в фоне играет тот же notify.mp3,
        // что и на переднем плане, иначе было бы два звука сразу.
        await androidPlugin?.createNotificationChannel(
          AndroidNotificationChannel(
            notificationChannelId,
            AppLocale.strings.chatMessages,
            description: AppLocale.strings.chatMessagesDescription,
            importance: Importance.high,
            playSound: false,
            enableVibration: true,
          ),
        );
        await androidPlugin?.createNotificationChannel(
          AndroidNotificationChannel(
            silentNotificationChannelId,
            AppLocale.strings.chatMessagesSilent,
            description: AppLocale.strings.chatMessagesDescription,
            importance: Importance.high,
            playSound: false,
            enableVibration: false,
          ),
        );

        unawaited(PushService().init());
      }

      _notificationsReady = initialized == true;
      _notify();
    } catch (e) {
      debugPrint('Не удалось инициализировать уведомления: $e');
    }
  }

  Future<void> _showMessageNotification(String from, String text) async {
    if (!_notificationsReady) return;
    try {
      final details = AndroidNotificationDetails(
        soundEnabled ? notificationChannelId : silentNotificationChannelId,
        soundEnabled
            ? AppLocale.strings.chatMessages
            : AppLocale.strings.chatMessagesSilent,
        channelDescription: AppLocale.strings.chatMessagesDescription,
        // Обновлять название канала: иначе в настройках Android оно
        // останется на языке первого уведомления.
        channelAction: AndroidNotificationChannelAction.update,
        importance: Importance.high,
        priority: Priority.high,
        // Звук — notify.mp3 из _playNotificationSound, не звук канала.
        playSound: false,
        enableVibration: soundEnabled,
        groupKey: 'chat_messages',
      );
      await _notifications.show(
        messageNotificationId + _nextMessageNotificationId++,
        from,
        text,
        NotificationDetails(
          android: details,
          linux: const LinuxNotificationDetails(suppressSound: true),
        ),
      );
    } catch (e) {
      debugPrint('Не удалось показать уведомление: $e');
    }
  }

  Future<void> _playNotificationSound() async {
    if (!_soundEnabled) return;
    try {
      await _notificationPlayer.stop();
      await _notificationPlayer.play(AssetSource(notificationAsset));
    } catch (e) {
      debugPrint('Не удалось проиграть звук уведомления: $e');
    }
  }

  // ---------------- Foreground service / Wi-Fi binding ----------------

  /// IP, для которого bind уже выполнен: повторный bind на каждом опросе
  /// пересоздаёт NetworkCallback и может подвесить ожидающий Result.
  String? _boundIp;

  Future<bool> _bindToWifi({bool force = false}) async {
    if (!Platform.isAndroid) return true;
    if (!force && _boundIp != null && _boundIp == _deviceIp) return true;
    try {
      final ok = await _networkChannel
          .invokeMethod<bool>('bindToWifi')
          .timeout(const Duration(seconds: 10));
      if (ok == true) {
        _boundIp = _deviceIp;
        return true;
      }
      _boundIp = null;
      return false;
    } catch (e) {
      debugPrint('bindToWifi error: $e');
      _boundIp = null;
      return false;
    }
  }

  Future<void> _unbindWifi() async {
    if (!Platform.isAndroid) return;
    _boundIp = null;
    try {
      await _networkChannel.invokeMethod('unbind');
    } catch (e) {
      debugPrint('unbind error: $e');
    }
  }

  Future<void> _startForegroundService() async {
    if (!Platform.isAndroid) return;
    try {
      await _networkChannel.invokeMethod('startService');
    } catch (e) {
      debugPrint('startService error: $e');
    }
  }

  Future<void> _stopForegroundService() async {
    if (!Platform.isAndroid) return;
    try {
      await _networkChannel.invokeMethod('stopService');
    } catch (e) {
      debugPrint('stopService error: $e');
    }
  }

  Future<void> _setServiceConnected(bool connected) async {
    if (!Platform.isAndroid) return;
    try {
      await _networkChannel.invokeMethod('setServiceConnected', {
        'connected': connected,
      });
    } catch (e) {
      debugPrint('setServiceConnected error: $e');
    }
  }

  Future<bool> _closeApp() async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _networkChannel.invokeMethod<bool>('closeApp');
      return ok ?? false;
    } catch (e) {
      debugPrint('closeApp error: $e');
      return false;
    }
  }

  /// Сворачивает приложение (как «Домой»): Activity уходит в фон, а Dart,
  /// WebSocket и foreground-сервис продолжают работать.
  @override
  Future<void> moveToBackground() async {
    if (!Platform.isAndroid) return;
    try {
      await _networkChannel.invokeMethod<bool>('moveToBackground');
    } catch (e) {
      debugPrint('moveToBackground error: $e');
    }
  }

  // ---------------- Lifecycle ----------------

  @override
  void setForeground(bool isForeground) {
    if (_isForeground != isForeground) {
      debugPrint('App foreground: $isForeground');
    }
    _isForeground = isForeground;
  }

  // ---------------- Connection monitoring ----------------

  void _startConnectionMonitoring() {
    _scheduleConnectionCheck();
    _checkConnection();
  }

  bool get _shuttingDown => _disposed || _shutdown != null;

  void _scheduleConnectionCheck() {
    _connectionTimer?.cancel();
    if (_shuttingDown) return;
    _connectionTimer = Timer(_pollBackoff.interval, _checkConnection);
  }

  Future<void> _checkConnection() async {
    if (_shuttingDown) return;
    if (_isConnectAttemptRunning || _connection.isBusy) {
      _scheduleConnectionCheck();
      return;
    }

    if (_store.expirePending()) {
      _notify();
    }

    try {
      final deviceIp = await _wifiIp();
      if (_shuttingDown) return;
      final ipChanged = deviceIp != _deviceIp;
      _deviceIp = deviceIp;
      if (ipChanged) _notify();

      final onEsp32Network = deviceIp.startsWith('192.168.4.');
      // На Android вне сети платы связи нет, даже если сокет ещё не заметил разрыва
      var bound = !Platform.isAndroid || onEsp32Network;
      if (onEsp32Network) {
        bound = await _bindToWifi(force: ipChanged);
      } else if (_boundIp != null) {
        await _unbindWifi();
      }

      // Без bind запросы уйдут через мобильную сеть и бессмысленно ждут таймаута
      final reachable =
          bound && (_connection.isConnected || await _pingEsp32());
      if (_shuttingDown) return;

      if (!reachable) {
        _pollBackoff.onFailure();
        if (_connection.status != ConnectionStatus.disconnected) {
          await _connection.disconnect();
        }
        _wifiNameState = _WifiNameState.notConnected;
        _showNetworkHint = true;
        _notify();
        return;
      }

      _pollBackoff.onSuccess();
      _showNetworkHint = false;

      if (ipChanged ||
          _wifiNameState == _WifiNameState.notConnected ||
          _wifiNameState == _WifiNameState.wifiError) {
        await _updateWifiInfo();
      }

      if (_connection.status == ConnectionStatus.disconnected ||
          _connection.status == ConnectionStatus.error) {
        await _connectToEsp32();
      }
    } catch (e) {
      debugPrint('Ошибка проверки WiFi: $e');
      _wifiNameState = _WifiNameState.wifiError;
      _notify();
    } finally {
      _scheduleConnectionCheck();
    }
  }

  Future<String> _wifiIp() async {
    try {
      return await NetworkInfo().getWifiIP() ?? '';
    } catch (e) {
      debugPrint('Локальный IP недоступен: $e');
      return '';
    }
  }

  Future<bool> _pingEsp32() async {
    try {
      final response = await _httpClient
          .get(Uri.parse('http://$esp32Address/ping'))
          .timeout(const Duration(seconds: 2));
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('ESP32 не ответил на ping: $e');
      return false;
    }
  }

  Future<void> _updateWifiInfo() async {
    try {
      final response = await _httpClient
          .get(Uri.parse('http://$esp32Address/info'))
          .timeout(const Duration(seconds: 2));

      String? ssid;
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['ssid'] is String) {
          final value = decoded['ssid'] as String;
          if (value.isNotEmpty) ssid = value;
        }
      }
      if (ssid != null) {
        _wifiSsid = ssid;
        _wifiNameState = _WifiNameState.ssid;
      } else {
        _wifiNameState = _WifiNameState.deviceNetwork;
      }
      _notify();
    } catch (e) {
      debugPrint('Ошибка получения имени сети от ESP32: $e');
      _wifiNameState = _WifiNameState.deviceNetwork;
      _notify();
    }
  }

  // ---------------- Connect / disconnect ----------------

  Future<void> _connectToEsp32() async {
    if (_shuttingDown) return;
    if (_isConnectAttemptRunning || _connection.isConnecting) {
      debugPrint('⚠️ Уже подключаюсь, пропускаю');
      return;
    }
    _setConnectAttemptRunning(true);

    try {
      if (!await _bindToWifi()) {
        debugPrint('❌ Не удалось привязаться к Wi-Fi ESP32');
        _showNetworkHint = true;
        _notify();
        return;
      }

      debugPrint('Проверяю ping ESP32...');
      if (!await _pingEsp32()) {
        debugPrint('❌ ESP32 не отвечает на ping');
        _boundIp = null;
        return;
      }
      if (_shuttingDown) return;

      debugPrint('ESP32 доступен, подключаю WebSocket...');
      await _connection.connect();
    } finally {
      _setConnectAttemptRunning(false);
    }
  }

  void _setConnectAttemptRunning(bool running) {
    _isConnectAttemptRunning = running;
    _notify();
  }

  Future<void> connect() => _connectToEsp32();

  Future<void> disconnect() => _connection.disconnect();

  @override
  Future<void> reconnect() async {
    await _connection.disconnect();
    await Future.delayed(const Duration(milliseconds: 100));
    await _connectToEsp32();
  }

  void _onConnectionChanged() {
    _notify();
  }

  Future<void> _onConnectionEstablished() async {
    debugPrint('✅ Успешно подключено к ESP32');
    await _startForegroundService();
    await _setServiceConnected(true);
    _sendUserName();
  }

  Future<void> _onConnectionClosed() async {
    await _setServiceConnected(false);
    _channelBusy = false;
    _channelBusyTimer?.cancel();
    _channelBusyTimer = null;
    if (_store.failAllPending()) {
      _notify();
    }
  }

  void _sendUserName() {
    if (_connection.send(buildSetNameFrame(_myName))) {
      debugPrint('Отправлено имя: $_myName');
    }
  }

  /// Плата сообщила, что канал занят: ставим флаг на [_channelBusyHold],
  /// повторное уведомление продлевает его.
  void _markChannelBusy() {
    _channelBusy = true;
    _channelBusyTimer?.cancel();
    _channelBusyTimer = Timer(_channelBusyHold, () {
      if (_disposed) return;
      _channelBusy = false;
      _notify();
    });
    _notify();
  }

  /// BCL выключен: новых уведомлений о занятом канале не будет — снимаем
  /// флаг сразу, не дожидаясь таймера.
  void _clearChannelBusy() {
    _channelBusy = false;
    _channelBusyTimer?.cancel();
    _channelBusyTimer = null;
    _notify();
  }

  // ---------------- Incoming messages ----------------

  void _onFrame(String message) {
    if (_disposed) return;
    // Текст чужих сообщений не должен попадать в logcat release-сборки
    if (kDebugMode) debugPrint('📥 WebSocket: $message');

    final frame = parseIncomingFrame(message);

    switch (frame.kind) {
      case IncomingKind.ignore:
        return;
      case IncomingKind.ping:
        _connection.send('pong');
        return;
      case IncomingKind.system:
        _setSnack(localizedSystemText(frame.text, AppLocale.strings));
        _store.addSystem(frame.text);
        onMessageAdded?.call();
        if (frame.isChannelBusy) {
          // Плата отклонила первое ожидающее сообщение (очередь TX
          // разбирается по порядку): помечаем сразу, не дожидаясь
          // таймаута эха. Верно только при одном активном отправителе:
          // уведомление «Канал занят» рассылается всем клиентам, а
          // TX-очередь общая — при нескольких отправителях каждый
          // пометит неудачным своё первое ожидающее, хотя отброшен
          // был только головной элемент очереди одного отправителя.
          _store.failFirstPending();
          _markChannelBusy();
        } else if (frame.isTxQueueFull) {
          // Очередь переполнена — отклонён кадр, который только что
          // пытались поставить в очередь: последнее ожидающее.
          // Флаг занятости канала НЕ ставим: переполнение очереди
          // ничего не говорит об эфире.
          _store.failLastPending();
          _notify();
        } else if (frame.isBclDisabled) {
          // BCL выключен: блокировка канала снята на плате — снимаем
          // и флаг в приложении, не дожидаясь таймера.
          _clearChannelBusy();
        } else {
          _notify();
        }
        return;
      case IncomingKind.chat:
        break;
    }

    final outcome = _store.ingest(frame, myName: _myName);

    switch (outcome) {
      case IngestOutcome.duplicateIgnored:
        return;
      case IngestOutcome.echoConfirmed:
        _notify();
        return;
      case IngestOutcome.addedHistory:
        _notify();
        onMessageAdded?.call();
        return;
      case IngestOutcome.addedNew:
        _notify();
        onMessageAdded?.call();
        // Звук и на переднем плане, и в фоне: в фоне баннер без
        // звука легко пропустить, а звук канала отключён.
        _playNotificationSound();
        if (!_isForeground && (Platform.isAndroid || Platform.isLinux)) {
          _showMessageNotification(frame.from, frame.text);
        }
        return;
    }
  }

  // ---------------- User actions ----------------

  /// true — сообщение принято в отправку (поле ввода можно очищать);
  /// false — отклонено или не ушло, текст остаётся у пользователя.
  @override
  Future<bool> sendMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    if (!_connection.isConnected) {
      _setSnack(AppLocale.strings.noConnectionSnack);
      return false;
    }
    if (trimmed.characters.length > maxMessageLength) {
      _setSnack(AppLocale.strings.messageTooLongChars(maxMessageLength));
      return false;
    }

    final id = generateMessageId();

    if (!messageFitsFrame(_myName, trimmed, id: id)) {
      _setSnack(AppLocale.strings.messageTooLongAir);
      return false;
    }

    // BCL-команды: плата отвечает System-уведомлением, а эха не будет —
    // не добавляем команду в ленту и не ждём эхо, иначе через 38,5 с
    // она пометилась бы неудачной при сработавшей команде.
    if (isBclCommand(trimmed)) {
      final outgoing = buildMessageFrame(_myName, trimmed, id: id);
      if (!_connection.send(outgoing)) {
        _setSnack(AppLocale.strings.sendFailed);
        return false;
      }
      return true;
    }

    final message = _store.addOutgoing(id, _myName, trimmed);
    _notify();
    onMessageAdded?.call();

    final outgoing = buildMessageFrame(_myName, trimmed, id: id);
    if (!_connection.send(outgoing)) {
      _store.markFailed(message);
      _notify();
      _setSnack(AppLocale.strings.sendFailed);
      return false;
    }

    if (kDebugMode) debugPrint('Отправлено через WS: $outgoing');
    return true;
  }

  @override
  Future<void> toggleSound() async {
    _soundEnabled = !_soundEnabled;
    _notify();
    await _prefs?.setBool(soundPrefKey, _soundEnabled);
  }

  /// Возвращает текст ошибки или null при успехе.
  @override
  Future<String?> setName(String newName) async {
    newName = newName.trim();
    if (newName.characters.length > maxNameLength) {
      return AppLocale.strings.nameTooLongChars(maxNameLength);
    }
    final error = validateName(newName);
    if (error != null) return error;
    if (newName == _myName) return null;

    _myName = newName;
    await _prefs?.setString('user_name', _myName);
    _notify();

    if (_connection.isConnected) {
      _sendUserName();
    }
    return null;
  }

  /// Закрывает соединения, сервисы, уведомления и активность при выходе.
  /// На Android вся остановка (сервис, unbind, Activity, процесс) идёт одной
  /// цепочкой через `closeApp`, чтобы не останавливать и сразу заново
  /// запускать сервис. Возвращает true, если платформа закрывает приложение
  /// сама и вызывающему ничего закрывать не надо.
  bool _exitedViaPlatform = false;

  @override
  Future<bool> exit() async {
    debugPrint('App exit: disconnecting');
    await _stopMonitoringAndDisconnect();
    debugPrint('App exit: disconnected');
    if (Platform.isAndroid) {
      _boundIp = null;
      _exitedViaPlatform = await _closeApp();
      return _exitedViaPlatform;
    }
    return false;
  }
}

/// Что показывать как имя Wi-Fi сети. Локализованный текст подставляет
/// геттер `currentWifiName` по текущей локали.
enum _WifiNameState { notConnected, ssid, deviceNetwork, wifiError }
