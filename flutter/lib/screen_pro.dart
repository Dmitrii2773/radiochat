import 'dart:io';

import 'package:characters/characters.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';
import 'app_color.dart';
import 'app_design.dart';
import 'chat_controller.dart';
import 'chat_protocol.dart';
import 'info_dialog.dart';
import 'svg_icon.dart';
import 'update_service.dart';

class ChatScreen extends StatefulWidget {
  final bool isLinux;
  final ChatController Function()? controllerFactory;

  /// Общий контроллер и черновик из [ChatHome]: переживают смену дизайна.
  /// Если заданы, экран их не инициализирует и не уничтожает.
  final ChatController? sharedController;
  final TextEditingController? sharedDraft;

  const ChatScreen({
    super.key,
    required this.isLinux,
    this.controllerFactory,
    this.sharedController,
    this.sharedDraft,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  late final ChatController _controller;
  late final TextEditingController _textController;
  final TextEditingController _nameController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _inputFocusNode = FocusNode();
  late AppLifecycleState _appLifecycleState;
  bool _restoreKeyboardOnResume = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _appLifecycleState =
        WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed;

    _textController = widget.sharedDraft ?? TextEditingController();
    final shared = widget.sharedController;
    _controller = (shared ?? widget.controllerFactory?.call() ?? ChatController())
      ..onMessageAdded = _scrollToBottom
      ..onSnackBar = _showSnackBar
      ..addListener(_onControllerChanged);
    if (shared == null) _controller.init();

    if (shared == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        UpdateService().checkForUpdate();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    debugPrint('App lifecycle: $state');
    if (_appLifecycleState == AppLifecycleState.resumed &&
        state != AppLifecycleState.resumed) {
      _restoreKeyboardOnResume = !widget.isLinux &&
          Theme.of(context).platform == TargetPlatform.android &&
          _inputFocusNode.hasFocus &&
          View.of(context).viewInsets.bottom > 0;
    }
    _appLifecycleState = state;
    _controller.setForeground(state == AppLifecycleState.resumed);

    if (state == AppLifecycleState.resumed && _restoreKeyboardOnResume) {
      _restoreKeyboardOnResume = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            _appLifecycleState != AppLifecycleState.resumed ||
            !_controller.isConnected ||
            !_inputFocusNode.hasFocus ||
            ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
        // Android can hide the IME on Home while Flutter keeps field focus.
        // requestFocus() on that same node does nothing; show the current
        // text-input client again, only if its keyboard was open on departure.
        SystemChannels.textInput.invokeMethod<void>('TextInput.show');
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // При смене дизайна новый экран подписывается раньше, чем уничтожается
    // старый: чужие колбэки не трогаем.
    if (_controller.onMessageAdded == _scrollToBottom) {
      _controller.onMessageAdded = null;
    }
    if (_controller.onSnackBar == _showSnackBar) {
      _controller.onSnackBar = null;
    }
    _controller.removeListener(_onControllerChanged);
    if (widget.sharedController == null) _controller.dispose();
    if (widget.sharedDraft == null) _textController.dispose();
    _nameController.dispose();
    _inputFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _onMenuSelected(_MenuAction action) async {
    switch (action) {
      case _MenuAction.color:
        await showColorDialog(context);
        break;
      case _MenuAction.design:
        await showDesignDialog(context);
        break;
      case _MenuAction.rename:
        await _showChangeNameDialog();
        break;
      case _MenuAction.info:
        await showInfoDialog(context);
        break;
      case _MenuAction.exit:
        await _confirmExit();
        break;
    }
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// Насколько далеко от низа (в px) пользователь ещё считается «у низа»:
  /// список перевёрнут, 0 — самое новое сообщение.
  static const _scrollBottomThreshold = 100.0;

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      // Не вырываем пользователя из истории: скроллим вниз, только если
      // он уже у низа (или рядом).
      if (_scrollController.position.pixels > _scrollBottomThreshold) return;
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  // ============================
  // Actions
  // ============================

  Future<void> _send() async {
    if (!_controller.isConnected) return;

    // Keep typing after a send-button tap. Do this before awaiting so a late
    // completion cannot take focus from another field or a disposed screen.
    _inputFocusNode.requestFocus();
    final draft = _textController.text;
    final text = draft.trim();
    if (text.isEmpty) return;

    // Канал занят: плата отклонит отправку, не тратим попытку.
    // Команды BCL — исключение: плата перехватывает их до ожидания BCL,
    // и только ими можно снять блокировку, пока флаг держится.
    if (_controller.channelBusy && !isBclCommand(text)) {
      _showSnackBar('Канал занят, подождите');
      return;
    }

    final sent = await _controller.sendMessage(text);
    if (!mounted) return;
    if (sent && _textController.text == draft) _textController.clear();
  }

  Future<void> _showChangeNameDialog() async {
    _nameController.text = _controller.myName;

    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Изменить имя'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _nameController,
                maxLength: _controller.maxNameLength,
                decoration: const InputDecoration(
                  labelText: 'Ваше имя в чате',
                  border: OutlineInputBorder(),
                  hintText: 'Введите новое имя',
                ),
                autofocus: true,
              ),
              const SizedBox(height: 10),
              Text(
                'Текущее имя: ${_controller.myName}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена'),
            ),
            ElevatedButton(
              onPressed: () async {
                final newName = _nameController.text.trim();
                final error = await _controller.setName(newName);
                if (error != null) {
                  _showSnackBar(error);
                  return;
                }
                if (!context.mounted) return;
                Navigator.pop(context);
              },
              child: const Text('Сохранить'),
            ),
          ],
        );
      },
    );
  }

  /// Системный «Назад» на Android: спрашиваем, что делать, вместо того
  /// чтобы молча закрыть Activity и оборвать соединение при живом сервисе.
  Future<void> _onBackPressed() async {
    final action = await showDialog<_BackAction>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Выйти из радиочата?'),
          content: const Text(
            '«Выйти» — приложение закроется, соединение с УПТС-РК1 '
            'разорвётся, уведомление «Радиочат» будет снято, новые '
            'сообщения приходить не будут.\n\n'
            '«Свернуть» — приложение уйдёт в фон, связь с УПТС-РК1 '
            'сохранится, о новых сообщениях будут приходить уведомления.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, _BackAction.cancel),
              child: const Text('Отмена'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, _BackAction.minimize),
              child: const Text('Свернуть'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, _BackAction.exit),
              child: const Text('Выйти'),
            ),
          ],
        );
      },
    );
    if (!mounted) return;
    switch (action) {
      case _BackAction.minimize:
        await _controller.moveToBackground();
        break;
      case _BackAction.exit:
        await _exit();
        break;
      case _BackAction.cancel:
      case null:
        break;
    }
  }

  Future<void> _confirmExit() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Выйти из радиочата?'),
          content: const Text(
            'Соединение с УПТС-РК1 будет закрыто, уведомления сняты, '
            'новые сообщения приходить не будут.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Выйти'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;
    debugPrint('App exit: dialog confirmed');
    await _exit();
  }

  Future<void> _exit() async {
    final closedByPlatform = await _controller.exit();
    if (closedByPlatform) return;

    if (Platform.isAndroid) {
      await SystemNavigator.pop();
    } else {
      debugPrint('App exit: closing desktop window');
      await windowManager.close();
    }
  }

  // ============================
  // Build
  // ============================

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final appColor = AppColor.current.value;
    final isConnected = _controller.isConnected;
    final messages = _controller.messages;

    String statusText = '';
    Color statusColor = Colors.grey;
    // На светлой теме голые Colors.green/orange/red для мелкого текста
    // полосы читаются слабо — берём тёмные оттенки, как уже сделано
    // для янтарного (amber[300] / amber[800] в _buildSystemPill).
    final isDark = Theme.of(context).brightness == Brightness.dark;

    switch (_controller.connectionStatus) {
      case ConnectionStatus.disconnected:
        statusText = _controller.networkHint.isNotEmpty
            ? _controller.networkHint
            : 'Нет подключения';
        statusColor = isDark ? Colors.red : Colors.red.shade700;
        break;
      case ConnectionStatus.connecting:
        statusText = 'Подключение к УПТС-РК1...';
        statusColor = isDark ? Colors.orange : Colors.orange.shade800;
        break;
      case ConnectionStatus.connected:
        statusText = 'Подключено к УПТС-РК1';
        statusColor = isDark ? Colors.green : Colors.green.shade800;
        break;
      case ConnectionStatus.error:
        statusText = _controller.connectionError;
        statusColor = isDark ? Colors.red : Colors.red.shade700;
        break;
    }

    // Полоса канала: при связи показывает ЗАНЯТ/НЕ ЗАНЯТ, иначе — статус
    // подключения. Янтарный — только занятый канал. Плата сама состояние
    // канала не сообщает: "НЕ ЗАНЯТ" значит лишь то, что за последние
    // 10 с не было уведомления "Канал занят", а не измеренную свободу.
    final channelBusy = _controller.channelBusy;
    final isChannelState =
        _controller.connectionStatus == ConnectionStatus.connected;
    final channelText = isChannelState
        ? (channelBusy ? 'КАНАЛ ЗАНЯТ' : 'КАНАЛ НЕ ЗАНЯТ')
        : statusText;
    Color stripColor = statusColor;
    if (isChannelState && channelBusy) {
      stripColor = isDark ? Colors.amber : Colors.amber.shade800;
    }
    final channelFree = isChannelState && !channelBusy;
    // Цвет точки статуса: яркий при свободной связи, иначе — цвет полосы
    // (занят / статус подключения). Считается один раз: раньше тот же
    // тернарник повторялся у точки и её свечения в шапке и в полосе.
    final dotColor = channelFree ? const Color(0xFF69F0AE) : stripColor;
    final deviceIp = _controller.deviceIp;
    final deviceSubtitle =
        deviceIp.isEmpty ? 'УПТС-РК1' : 'УПТС-РК1 • $deviceIp';

    final body = Column(
      children: [
        if (widget.isLinux)
          Container(
            height: 32,
            color: scheme.surfaceContainerHighest,
            child: Row(
              children: [
                Expanded(
                  child: DragToMoveArea(
                    child: Container(
                      padding: const EdgeInsets.only(left: 12),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Radiochat Core',
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  color: scheme.onSurfaceVariant,
                  icon: const Icon(Icons.minimize, size: 16),
                  onPressed: () => windowManager.minimize(),
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  color: scheme.onSurfaceVariant,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => windowManager.close(),
                ),
              ],
            ),
          ),
        Expanded(
          child: Scaffold(
            appBar: AppBar(
              automaticallyImplyLeading: false,
              centerTitle: false,
              titleSpacing: 12,
              title: Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: dotColor.withValues(alpha: 0.7),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Радиочат',
                          style: TextStyle(
                            color: appColor.onBar,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          deviceSubtitle,
                          style: TextStyle(
                            color: appColor.onBar.withValues(alpha: 0.75),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              backgroundColor: appColor.barColor,
              actions: [
                IconButton(
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 48, minHeight: 48),
                  icon: SvgIcon(
                    _controller.soundEnabled ? 'bell-ring' : 'bell-off',
                    size: 20,
                    color: appColor.onBar.withValues(alpha: 0.7),
                  ),
                  onPressed: _controller.toggleSound,
                  tooltip: _controller.soundEnabled
                      ? 'Выключить звук'
                      : 'Включить звук',
                  color: appColor.onBar.withValues(alpha: 0.7),
                ),
                PopupMenuButton<_MenuAction>(
                  icon: Icon(
                    Icons.more_vert,
                    size: 20,
                    color: appColor.onBar.withValues(alpha: 0.7),
                  ),
                  tooltip: 'Меню',
                  onSelected: _onMenuSelected,
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: _MenuAction.color,
                      child: Row(
                        children: [
                          SvgIcon('theme', size: 20, color: scheme.onSurface),
                          const SizedBox(width: 12),
                          const Text('Цвет приложения'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: _MenuAction.design,
                      child: Row(
                        children: [
                          SvgIcon(
                            'design',
                            size: 20,
                            color: scheme.onSurface,
                          ),
                          const SizedBox(width: 12),
                          const Text('Дизайн'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: _MenuAction.rename,
                      child: Row(
                        children: [
                          SvgIcon('rename', size: 20, color: scheme.onSurface),
                          const SizedBox(width: 12),
                          const Text('Изменить имя'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: _MenuAction.info,
                      child: Row(
                        children: [
                          SvgIcon('info', size: 20, color: scheme.onSurface),
                          const SizedBox(width: 12),
                          const Text('О приложении'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: _MenuAction.exit,
                      child: Row(
                        children: [
                          SvgIcon('exit', size: 20, color: scheme.onSurface),
                          const SizedBox(width: 12),
                          const Text('Выйти'),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            body: Column(
              children: [
                _ChannelStrip(
                  controller: _controller,
                  scheme: scheme,
                  stripColor: stripColor,
                  dotColor: dotColor,
                  channelText: channelText,
                  isChannelState: isChannelState,
                ),
                Expanded(
                  child: _MessageList(
                    messages: messages,
                    scrollController: _scrollController,
                    scheme: scheme,
                    isConnected: isConnected,
                  ),
                ),
                _Composer(
                  textController: _textController,
                  focusNode: _inputFocusNode,
                  isConnected: isConnected,
                  channelBusy: channelBusy,
                  onSend: _send,
                  scheme: scheme,
                  maxMessageLength: _controller.maxMessageLength,
                ),
              ],
            ),
          ),
        ),
      ],
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBackPressed();
      },
      child: body,
    );
  }
}


// ============================
// Чистые помощники экрана (без состояния)
// ============================

String _formatTime(DateTime time) {
  final h = time.hour.toString().padLeft(2, '0');
  final m = time.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

Widget _buildStatusIcon(Message msg, ColorScheme scheme) {
  // Статусы видны только на своих сообщениях: время и галочки берём
  // светлее, чтобы читались на primaryContainer.
  final color = scheme.onPrimaryContainer.withValues(alpha: 0.7);
  switch (msg.status) {
    case MessageStatus.sending:
      return Icon(
        Icons.schedule,
        size: 12,
        color: color,
      );
    case MessageStatus.delivered:
      return Icon(
        Icons.done,
        size: 12,
        color: color,
      );
    case MessageStatus.failed:
      return Tooltip(
        message: 'УПТС-РК1 не подтвердил приём',
        child: Icon(
          Icons.error_outline,
          size: 12,
          color: scheme.error,
        ),
      );
  }
}

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

  /// Разрыв группы по времени: сообщения одного отправителя с паузой
  /// дольше этого интервала показываются как отдельные группы.
const _groupGap = Duration(minutes: 5);

/// Начинает ли [msg] новую группу после [prev]: другой отправитель,
/// системное сообщение, смена дня или пауза дольше [_groupGap].
bool _breaksGroup(Message? prev, Message msg) {
  if (prev == null) return true;
  if (prev.from != msg.from) return true;
  if (prev.isSystem || msg.isSystem) return true;
  if (!_isSameDay(prev.timestamp, msg.timestamp)) return true;
  return msg.timestamp.difference(prev.timestamp).abs() > _groupGap;
}

/// Подпись разделителя дней: «Сегодня», «Вчера» или дата.
String _formatDay(DateTime day) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final that = DateTime(day.year, day.month, day.day);
  final diff = today.difference(that).inDays;
  if (diff == 0) return 'Сегодня';
  if (diff == 1) return 'Вчера';
  return '${day.day.toString().padLeft(2, '0')}.'
      '${day.month.toString().padLeft(2, '0')}.${day.year}';
}

Widget _buildDayDivider(String text, ColorScheme scheme) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3),
    decoration: BoxDecoration(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
    ),
  );
}

/// Служебное уведомление платы: центрированная строка-лог.
Widget _buildSystemPill(BuildContext context, Message msg, ColorScheme scheme) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    decoration: BoxDecoration(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      msg.text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 12,
        color: isDark ? Colors.amber[300] : Colors.amber[800],
      ),
    ),
  );
}

/// Аватар собеседника: первая буква имени.
Widget _buildAvatar(Message msg, ColorScheme scheme) {
  final letter =
      msg.from.characters.isEmpty ? '?' : msg.from.characters.first;
  return Container(
    width: 32,
    height: 32,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: scheme.tertiaryContainer,
      shape: BoxShape.circle,
    ),
    child: Text(
      letter,
      style: TextStyle(
        color: scheme.onTertiaryContainer,
        fontWeight: FontWeight.bold,
        fontSize: 14,
      ),
    ),
  );
}

// ============================
// Виджеты экрана
// ============================

/// Полоса канала: точка статуса, подпись канала, имя, WiFi, кнопка
/// «Подключить» при отсутствии связи.
class _ChannelStrip extends StatelessWidget {
  const _ChannelStrip({
    required this.controller,
    required this.scheme,
    required this.stripColor,
    required this.dotColor,
    required this.channelText,
    required this.isChannelState,
  });

  final ChatController controller;
  final ColorScheme scheme;
  final Color stripColor;
  final Color dotColor;
  final String channelText;
  final bool isChannelState;

  @override
  Widget build(BuildContext context) {
    final isConnected = controller.isConnected;
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      color: stripColor.withAlpha(26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: dotColor.withValues(alpha: 0.6),
                      blurRadius: 5,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  channelText,
                  style: isChannelState
                      ? TextStyle(
                          color: stripColor,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                          letterSpacing: 1,
                          fontSize: 13,
                        )
                      : TextStyle(
                          color: stripColor,
                          fontWeight: FontWeight.bold,
                        ),
                ),
              ),
              if (isConnected) ...[
                Text(
                  controller.myName,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (controller.connectionStatus ==
                      ConnectionStatus.error ||
                  controller.connectionStatus ==
                      ConnectionStatus.disconnected)
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: stripColor,
                    side: BorderSide(color: stripColor),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12),
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: controller.isBusy
                      ? null
                      : () => controller.reconnect(),
                  child: controller.isBusy
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: stripColor,
                          ),
                        )
                      : const Text('Подключить'),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'WiFi: ${controller.currentWifiName}',
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (controller.notificationsDenied)
            Text(
              'Уведомления запрещены: в фоне сообщения не видны',
              style: TextStyle(
                fontSize: 11,
                color: scheme.error,
              ),
            ),
        ],
      ),
    );
  }
}

/// Список сообщений: пустое состояние или перевёрнутый ListView
/// с группами, разделителями дней и строками-логами платы.
class _MessageList extends StatefulWidget {
  const _MessageList({
    required this.messages,
    required this.scrollController,
    required this.scheme,
    required this.isConnected,
  });

  final List<Message> messages;
  final ScrollController scrollController;
  final ColorScheme scheme;
  final bool isConnected;

  @override
  State<_MessageList> createState() => _MessageListState();
}

class _MessageListState extends State<_MessageList> {
  /// Сообщения, которые уже были в списке на прошлой сборке.
  Set<Message> _known = Set<Message>.identity();

  /// Появившиеся с прошлой сборки: только они анимируются. История,
  /// открытая вместе с экраном или прокруткой, не мигает.
  final Set<Message> _fresh = Set<Message>.identity();

  @override
  void initState() {
    super.initState();
    _known.addAll(widget.messages);
  }

  void _collectFresh() {
    _fresh
      ..clear()
      ..addAll(widget.messages.where((m) => !_known.contains(m)));
    _known = Set<Message>.identity()..addAll(widget.messages);
  }

  @override
  Widget build(BuildContext context) {
    _collectFresh();
    final messages = widget.messages;
    final scrollController = widget.scrollController;
    final scheme = widget.scheme;
    final isConnected = widget.isConnected;

    return messages.isEmpty
    ? Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cell_tower,
              size: 64,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              isConnected ? 'Эфир пуст' : 'Нет подключения',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isConnected
                  ? 'Отправьте первое сообщение в эфир'
                  : 'Подключитесь к УПТС-РК1',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      )
    : ListView.builder(
        controller: scrollController,
        reverse: true,
        itemCount: messages.length,
        // Новое сообщение сдвигает индексы: по ключу элемент сохраняет
        // своё состояние, и начатая анимация не обрывается.
        findChildIndexCallback: (key) {
          final i = messages.indexOf((key as ObjectKey).value as Message);
          return i < 0 ? null : messages.length - 1 - i;
        },
        itemBuilder: (context, index) {
          // Список перевёрнут: index 0 — последнее сообщение.
          final i = messages.length - 1 - index;
          final msg = messages[i];
          final prev = i > 0 ? messages[i - 1] : null;
          final next = i < messages.length - 1
              ? messages[i + 1]
              : null;
          final dayChanged = prev == null ||
              !_isSameDay(prev.timestamp, msg.timestamp);
          // Имя и аватар — один раз на группу сообщений
          // одного отправителя подряд (с паузой до 5 минут).
          final showHeader = _breaksGroup(prev, msg);
          final isLastInGroup =
              next == null || _breaksGroup(msg, next);

          // Служебное уведомление платы — строкой-логом.
          if (msg.isSystem) {
            return _Appear(
              key: ObjectKey(msg),
              animate: _fresh.remove(msg),
              child: Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 2),
                child: Center(
                    child: _buildSystemPill(context, msg, scheme)),
              ),
            );
          }

          final Widget leading = msg.isMe
              ? const SizedBox.shrink()
              : showHeader
                  ? _buildAvatar(msg, scheme)
                  : const SizedBox(width: 32);

          final item = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (dayChanged)
                Padding(
                  padding: const EdgeInsets.only(
                      top: 6, bottom: 4),
                  child: Center(
                    child: _buildDayDivider(
                        _formatDay(msg.timestamp), scheme),
                  ),
                ),
              Padding(
                padding: EdgeInsets.only(
                  top: showHeader ? 4 : 1,
                  bottom: 1,
                  left: 12,
                  right: 12,
                ),
                child: Row(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    leading,
                    if (!msg.isMe)
                      const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: msg.isMe
                            ? CrossAxisAlignment.end
                            : CrossAxisAlignment.start,
                        children: [
                          if (showHeader && !msg.isMe) ...[
                            Text(
                              msg.from,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: scheme.tertiary,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 4),
                          ],
                          _Bubble(
                            msg: msg,
                            scheme: scheme,
                            isLastInGroup: isLastInGroup,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          return _Appear(
            key: ObjectKey(msg),
            animate: _fresh.remove(msg),
            child: item,
          );
        },
      );
  }
}

/// Появление нового сообщения: строка раскрывается по высоте (старые
/// плавно уезжают вверх), проявляется и чуть поднимается снизу.
/// [animate] учитывается только при создании элемента.
class _Appear extends StatefulWidget {
  const _Appear({super.key, required this.animate, required this.child});

  final bool animate;
  final Widget child;

  @override
  State<_Appear> createState() => _AppearState();
}

class _AppearState extends State<_Appear> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: widget.animate ? 0 : 1,
  );
  late final CurvedAnimation _curve =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  late final Animation<Offset> _offset =
      Tween<Offset>(begin: const Offset(0, 0.25), end: Offset.zero)
          .animate(_curve);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Системная настройка «убрать анимации».
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (!_controller.isCompleted && !_controller.isAnimating) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizeTransition(
      sizeFactor: _curve,
      axisAlignment: -1,
      child: FadeTransition(
        opacity: _curve,
        child: SlideTransition(position: _offset, child: widget.child),
      ),
    );
  }
}

/// Поле ввода и кнопка отправки.
class _Composer extends StatelessWidget {
  const _Composer({
    required this.textController,
    required this.focusNode,
    required this.isConnected,
    required this.channelBusy,
    required this.onSend,
    required this.scheme,
    required this.maxMessageLength,
  });

  final TextEditingController textController;
  final FocusNode focusNode;
  final bool isConnected;
  final bool channelBusy;
  final VoidCallback onSend;
  final ColorScheme scheme;
  final int maxMessageLength;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: TextField(
              controller: textController,
              focusNode: focusNode,
              enabled: isConnected,
              minLines: 1,
              maxLines: 4,
              // Сообщение — одна строка: переводы строк
              // запрещены, длинные тексты переносятся визуально.
              inputFormatters: [
                FilteringTextInputFormatter.deny(
                    RegExp(r'[\r\n]')),
              ],
              maxLength: maxMessageLength,
              // Счётчик — внутри поля, а не под ним: иначе поле
              // выше видимой рамки и кнопка не по центру рамки.
              buildCounter: (
                context, {
                required currentLength,
                required isFocused,
                maxLength,
              }) {
                return const SizedBox.shrink();
              },
              textInputAction: TextInputAction.send,
              keyboardType: TextInputType.text,
              decoration: InputDecoration(
                hintText: isConnected
                    ? 'Сообщение в эфир...'
                    : 'Нет связи с УПТС-РК1',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                // Суффикс Flutter показывает только когда «всплывает»
                // подпись поля, а подписи у поля нет и пустое
                // неактивное поле не всплывает никогда — без этого
                // суффикс остаётся с прозрачностью 0 и не виден.
                floatingLabelBehavior:
                    FloatingLabelBehavior.always,
                suffix: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: textController,
                  builder: (context, value, child) {
                    return Text(
                      '${value.text.length}/$maxMessageLength',
                      style: const TextStyle(fontSize: 11),
                    );
                  },
                ),
              ),
              // A chat send is not the end of editing. The default
              // send action unfocuses the field before onSubmitted.
              onEditingComplete: textController.clearComposing,
              onSubmitted: (_) => onSend(),
            ),
          ),
          const SizedBox(width: 10),
          _buildSendButton(),
        ],
      ),
    );
  }

  /// Круглая кнопка отправки — «тангента»: при занятом канале янтарная
  /// и неактивна, без связи — серая.
  Widget _buildSendButton() {
    final Color bg;
    final Color fg;
    final String tooltip;
    if (!isConnected) {
      bg = scheme.surfaceContainerHighest;
      fg = scheme.onSurfaceVariant;
      tooltip = 'Нет связи с УПТС-РК1';
    } else if (channelBusy) {
      bg = Colors.amber;
      fg = Colors.black87;
      tooltip = 'Канал занят';
    } else {
      bg = scheme.primary;
      fg = scheme.onPrimary;
      tooltip = 'Отправить';
    }
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 52,
        height: 52,
        child: Material(
          color: bg,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            // Кнопка остаётся рабочей и при занятом канале: _send() сам
            // решает — команды BCL проходят, остальное отклоняется.
            onTap: !isConnected ? null : onSend,
            child: Icon(Icons.send, color: fg, size: 24),
          ),
        ),
      ),
    );
  }
}

/// Пузырь сообщения. У последнего в группе один угол прямой —
/// «хвостик» группы, как в мессенджерах.
class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.msg,
    required this.scheme,
    required this.isLastInGroup,
  });

  final Message msg;
  final ColorScheme scheme;
  final bool isLastInGroup;

  @override
  Widget build(BuildContext context) {
    final tail = isLastInGroup ? 4.0 : 16.0;
    return Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.75,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: msg.isMe
            ? scheme.primaryContainer
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(msg.isMe ? 16 : tail),
          bottomRight: Radius.circular(msg.isMe ? tail : 16),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            msg.text,
            style: TextStyle(
              color: msg.isMe ? scheme.onPrimaryContainer : scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                _formatTime(msg.timestamp),
                style: TextStyle(
                  fontSize: 10,
                  color: msg.isMe
                      ? scheme.onPrimaryContainer.withValues(alpha: 0.7)
                      : scheme.onSurfaceVariant,
                ),
              ),
              if (msg.isMe) ...[
                const SizedBox(width: 4),
                _buildStatusIcon(msg, scheme),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

enum _BackAction { cancel, minimize, exit }

/// Пункты меню ⋮ в шапке: цвет, имя, «О приложении», выход.
enum _MenuAction { color, design, rename, info, exit }
