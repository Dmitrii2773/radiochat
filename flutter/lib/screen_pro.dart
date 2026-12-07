import 'package:characters/characters.dart';
import 'package:flutter/material.dart';

import 'app_color.dart';
import 'chat_controller_contract.dart';
import 'chat_screen_base.dart';
import 'chat_widgets.dart';

class ChatScreen extends StatefulWidget {
  final bool isLinux;
  final ChatControllerContract Function()? controllerFactory;

  /// Общий контроллер и черновик из [ChatHome]: переживают смену дизайна.
  /// Если заданы, экран их не инициализирует и не уничтожает.
  final ChatControllerContract? sharedController;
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

class _ChatScreenState extends State<ChatScreen>
    with WidgetsBindingObserver, ChatScreenBase<ChatScreen> {
  @override
  ChatControllerContract? get sharedController => widget.sharedController;
  @override
  TextEditingController? get sharedDraft => widget.sharedDraft;
  @override
  ChatControllerContract Function()? get controllerFactory =>
      widget.controllerFactory;
  @override
  bool get isLinux => widget.isLinux;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    initChat();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    handleLifecycle(state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    disposeChat();
    super.dispose();
  }

  Future<void> _onMenuSelected(MenuAction action) =>
      handleMenuAction(context, action,
          onRename: showChangeNameDialog, onExit: confirmExit);

  /// Круглая кнопка отправки — «тангента»: при занятом канале янтарная
  /// и неактивна, без связи — серая.
  Widget _buildSendButton(
      bool isConnected, bool channelBusy, ColorScheme scheme) {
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
            // Кнопка остаётся рабочей и при занятом канале: send() сам
            // решает — команды BCL проходят, остальное отклоняется.
            onTap: !isConnected ? null : send,
            child: Icon(Icons.send, color: fg, size: 24),
          ),
        ),
      ),
    );
  }

  // ============================
  // Actions
  // ============================

  // ============================
  // Build
  // ============================

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final appColor = AppColor.current.value;
    final isConnected = controller.isConnected;
    final messages = controller.messages;

    // На светлой теме голые Colors.green/orange/red для мелкого текста
    // полосы читаются слабо — берём тёмные оттенки, как уже сделано
    // для янтарного (amber[300] / amber[800] в системной плашке).
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final status = connectionStatusLabel(
      controller,
      disconnected: isDark ? Colors.red : Colors.red.shade700,
      connecting: isDark ? Colors.orange : Colors.orange.shade800,
      connected: isDark ? Colors.green : Colors.green.shade800,
      error: isDark ? Colors.red : Colors.red.shade700,
    );
    final statusText = status.text;
    final statusColor = status.color;

    // Полоса канала: при связи показывает ЗАНЯТ/НЕ ЗАНЯТ, иначе — статус
    // подключения. Янтарный — только занятый канал. Плата сама состояние
    // канала не сообщает: "НЕ ЗАНЯТ" значит лишь то, что за последние
    // 10 с не было уведомления "Канал занят", а не измеренную свободу.
    final channelBusy = controller.channelBusy;
    final isChannelState =
        controller.connectionStatus == ConnectionStatus.connected;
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

    final body = Column(
      children: [
        if (widget.isLinux)
          LinuxTitleBar(
            backgroundColor: scheme.surfaceContainerHighest,
            textColor: scheme.onSurface,
            iconColor: scheme.onSurfaceVariant,
          ),
        Expanded(
          child: Scaffold(
            appBar: AppBar(
              automaticallyImplyLeading: false,
              centerTitle: false,
              titleSpacing: 12,
              title: ChatHeaderTitle(
                dotColor: dotColor,
                deviceIp: controller.deviceIp,
                titleColor: appColor.onBar,
                subtitleColor: appColor.onBar.withValues(alpha: 0.75),
              ),
              backgroundColor: appColor.barColor,
              actions: [
                SoundButton(
                  controller: controller,
                  color: appColor.onBar.withValues(alpha: 0.7),
                  constraints:
                      const BoxConstraints(minWidth: 48, minHeight: 48),
                ),
                ChatMenu(
                  actions: const [
                    MenuAction.color,
                    MenuAction.design,
                    MenuAction.rename,
                    MenuAction.info,
                    MenuAction.exit,
                  ],
                  onSelected: _onMenuSelected,
                  iconColor: appColor.onBar.withValues(alpha: 0.7),
                  itemIconColor: scheme.onSurface,
                ),
              ],
            ),
            body: Column(
              children: [
                ChannelStrip(
                  controller: controller,
                  channelText: channelText,
                  channelTextStyle: isChannelState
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
                  dotColor: dotColor,
                  reconnectColor: stripColor,
                  warningColor: scheme.error,
                  backgroundColor: stripColor.withAlpha(26),
                  wifiText: 'WiFi: ${controller.currentWifiName}',
                  wifiStyle: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                  showMyName: true,
                  myNameStyle: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Expanded(
                  child: _MessageList(
                    messages: messages,
                    scrollController: scrollController,
                    scheme: scheme,
                    isConnected: isConnected,
                  ),
                ),
                MessageComposer(
                  textController: textController,
                  focusNode: inputFocusNode,
                  enabled: isConnected,
                  maxLength: controller.maxMessageLength,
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
                          '${value.text.characters.length}/${controller.maxMessageLength}',
                          style: const TextStyle(fontSize: 11),
                        );
                      },
                    ),
                  ),
                  onSend: send,
                  sendButton: _buildSendButton(
                      isConnected, channelBusy, scheme),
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
        if (!didPop) onBackPressed();
      },
      child: body,
    );
  }
}

// ============================
// Чистые помощники экрана (без состояния)
// ============================

  /// Разрыв группы по времени: сообщения одного отправителя с паузой
  /// дольше этого интервала показываются как отдельные группы.
const _groupGap = Duration(minutes: 5);

/// Начинает ли [msg] новую группу после [prev]: другой отправитель,
/// системное сообщение, смена дня или пауза дольше [_groupGap].
bool _breaksGroup(Message? prev, Message msg) {
  if (prev == null) return true;
  if (prev.from != msg.from) return true;
  if (prev.isSystem || msg.isSystem) return true;
  if (!isSameDay(prev.timestamp, msg.timestamp)) return true;
  return msg.timestamp.difference(prev.timestamp).abs() > _groupGap;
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
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return messages.isEmpty
    ? EmptyChatState(
        icon: Icons.cell_tower,
        title: isConnected ? 'Эфир пуст' : 'Нет подключения',
        subtitle: isConnected
            ? 'Отправьте первое сообщение в эфир'
            : 'Подключитесь к УПТС-РК1',
        iconColor: scheme.onSurfaceVariant,
        titleStyle: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: scheme.onSurfaceVariant,
        ),
        subtitleStyle: TextStyle(color: scheme.onSurfaceVariant),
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
              !isSameDay(prev.timestamp, msg.timestamp);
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
              child: SystemLine(
                text: msg.text,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.amber[300] : Colors.amber[800],
                ),
                padding: const EdgeInsets.only(top: 6, bottom: 2),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                innerPadding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 5),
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
                DayDivider(
                  text: formatDay(msg.timestamp),
                  style: TextStyle(
                      fontSize: 11, color: scheme.onSurfaceVariant),
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  innerPadding: const EdgeInsets.symmetric(
                      horizontal: 11, vertical: 3),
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
                formatTime(msg.timestamp),
                style: TextStyle(
                  fontSize: 10,
                  color: msg.isMe
                      ? scheme.onPrimaryContainer.withValues(alpha: 0.7)
                      : scheme.onSurfaceVariant,
                ),
              ),
              if (msg.isMe) ...[
                const SizedBox(width: 4),
                StatusIcon(
                  message: msg,
                  color:
                      scheme.onPrimaryContainer.withValues(alpha: 0.7),
                  errorColor: scheme.error,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
