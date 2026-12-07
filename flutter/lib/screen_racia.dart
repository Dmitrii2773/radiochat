import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';
import 'app_design.dart';
import 'chat_controller_contract.dart';
import 'chat_screen_base.dart';
import 'info_dialog.dart';
import 'svg_icon.dart';

// Палитра «Рации»: тёмное железо, LCD-полоса, янтарь. Экран тёмный всегда,
// цвета заданы явно и не зависят от системной темы.
const _raciaBg = Color(0xFF16181C);
const _raciaBar = Color(0xFF1F2227);
const _raciaLcd = Color(0xFF0B0D0F);
const _raciaFieldBorder = Color(0xFF2A2E33);
const _raciaText = Color(0xFFD7DBE0);
const _raciaMuted = Color(0xFF8A919C);
const _raciaAmber = Color(0xFFF5A623);
const _raciaAmberBright = Color(0xFFFFB000);
const _raciaGreenBright = Color(0xFF69F0AE);
const _raciaOwn = Color(0xFFFFCF6E);
const _raciaDisabled = Color(0xFF3A3E44);

class RaciaScreen extends StatefulWidget {
  final bool isLinux;
  final ChatControllerContract Function()? controllerFactory;

  /// Общий контроллер и черновик из [ChatHome]: переживают смену дизайна.
  /// Если заданы, экран их не инициализирует и не уничтожает.
  final ChatControllerContract? sharedController;
  final TextEditingController? sharedDraft;

  const RaciaScreen({
    super.key,
    required this.isLinux,
    this.controllerFactory,
    this.sharedController,
    this.sharedDraft,
  });

  @override
  State<RaciaScreen> createState() => _RaciaScreenState();
}

class _RaciaScreenState extends State<RaciaScreen>
    with WidgetsBindingObserver, ChatScreenBase<RaciaScreen> {
  @override
  ChatControllerContract? get sharedController => widget.sharedController;
  @override
  TextEditingController? get sharedDraft => widget.sharedDraft;
  @override
  ChatControllerContract Function()? get controllerFactory => widget.controllerFactory;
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

  // ============================
  // UI helpers
  // ============================

  /// Разделитель дней: центрированная строка моноширинным капсом.
  Widget _buildDayDivider(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: Center(
        child: Text(
          text.toUpperCase(),
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            letterSpacing: 3,
            color: _raciaMuted,
          ),
        ),
      ),
    );
  }

  /// Служебное уведомление платы: центрированная янтарная строка-лог.
  Widget _buildSystemLine(Message msg) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Center(
        child: Text(
          '— ${msg.text} —',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 12,
            color: _raciaAmberBright,
          ),
        ),
      ),
    );
  }

  /// Статус доставки своего сообщения — текстовыми галочками в строке лога.
  TextSpan _buildStatusSuffix(Message msg) {
    switch (msg.status) {
      case MessageStatus.sending:
        return const TextSpan(
          text: ' ✓',
          style: TextStyle(color: _raciaMuted),
        );
      case MessageStatus.delivered:
        return const TextSpan(
          text: ' ✓✓',
          style: TextStyle(color: _raciaMuted),
        );
      case MessageStatus.failed:
        return const TextSpan(
          text: ' ✕',
          style: TextStyle(color: Colors.red),
        );
    }
  }

  /// Сообщение — строкой аппаратного лога, без пузырей и аватаров:
  /// «21:12 АНТОХА: текст», свои — янтарным.
  Widget _buildLogRow(Message msg) {
    final time = formatTime(msg.timestamp);
    final name = msg.isMe ? 'Я' : msg.from.toUpperCase();
    final color = msg.isMe ? _raciaOwn : _raciaText;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 13,
            color: _raciaText,
          ),
          children: [
            TextSpan(
              text: '$time ',
              style: const TextStyle(color: _raciaMuted),
            ),
            TextSpan(
              text: '$name: ',
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),
            TextSpan(
              text: msg.text,
              style: TextStyle(color: color),
            ),
            if (msg.isMe) _buildStatusSuffix(msg),
          ],
        ),
      ),
    );
    if (msg.isMe && msg.status == MessageStatus.failed) {
      return Tooltip(
        message: 'УПТС-РК1 не подтвердил приём',
        child: row,
      );
    }
    return row;
  }

  /// Круглая кнопка-тангента с надписью PTT: янтарная, когда можно
  /// передавать; серая без связи или при занятом канале. При занятом канале
  /// нажатие всё равно проходит — команды BCL надо отправить именно тогда,
  /// а обычные сообщения отклоняет уже send().
  Widget _buildSendButton() {
    final channelBusy = controller.channelBusy;
    final isConnected = controller.isConnected;
    final Color bg;
    final String tooltip;
    if (!isConnected) {
      bg = _raciaDisabled;
      tooltip = 'Нет связи с УПТС-РК1';
    } else if (channelBusy) {
      bg = _raciaDisabled;
      tooltip = 'Канал занят';
    } else {
      bg = _raciaAmber;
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
            onTap: !isConnected ? null : send,
            child: const Center(
              child: Text(
                'PTT',
                style: TextStyle(
                  color: Colors.black87,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _onMenuSelected(_MenuAction action) async {
    switch (action) {
      case _MenuAction.rename:
        await showChangeNameDialog();
        break;
      case _MenuAction.design:
        await showDesignDialog(context);
        break;
      case _MenuAction.info:
        await showInfoDialog(context);
        break;
      case _MenuAction.exit:
        await confirmExit();
        break;
    }
  }

  // ============================
  // Actions
  // ============================

  // ============================
  // Build
  // ============================

  @override
  Widget build(BuildContext context) {
    final isConnected = controller.isConnected;
    final messages = controller.messages;

    String statusText = '';
    Color statusColor = Colors.grey;

    switch (controller.connectionStatus) {
      case ConnectionStatus.disconnected:
        statusText = controller.networkHint.isNotEmpty
            ? controller.networkHint
            : 'Нет подключения';
        statusColor = Colors.red;
        break;
      case ConnectionStatus.connecting:
        statusText = 'Подключение к УПТС-РК1...';
        statusColor = Colors.orange;
        break;
      case ConnectionStatus.connected:
        statusText = 'Подключено к УПТС-РК1';
        statusColor = Colors.green;
        break;
      case ConnectionStatus.error:
        statusText = controller.connectionError;
        statusColor = Colors.red;
        break;
    }

    // LCD-полоса: при связи показывает СВОБОДЕН/ЗАНЯТ, иначе — статус
    // подключения. Янтарный — только занятый канал. Частоты и номера
    // канала здесь нет: канал ровно один, а частоту приложение с рации
    // не считывает.
    final channelBusy = controller.channelBusy;
    final isChannelState =
        controller.connectionStatus == ConnectionStatus.connected;
    final channelText = isChannelState
        ? (channelBusy ? 'КАНАЛ ЗАНЯТ' : 'КАНАЛ СВОБОДЕН')
        : statusText;
    Color stripColor = statusColor;
    if (isChannelState && channelBusy) stripColor = _raciaAmberBright;
    final channelFree = isChannelState && !channelBusy;
    final deviceIp = controller.deviceIp;
    final deviceSubtitle =
        deviceIp.isEmpty ? 'УПТС-РК1' : 'УПТС-РК1 • $deviceIp';
    final ledColor = channelFree ? _raciaGreenBright : stripColor;

    final body = Column(
      children: [
        if (widget.isLinux)
          Container(
            height: 32,
            color: _raciaBar,
            child: Row(
              children: [
                Expanded(
                  child: DragToMoveArea(
                    child: Container(
                      padding: const EdgeInsets.only(left: 12),
                      alignment: Alignment.centerLeft,
                      child: const Text(
                        'Radiochat Core',
                        style: TextStyle(
                          color: _raciaText,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  color: _raciaMuted,
                  icon: const Icon(Icons.minimize, size: 16),
                  onPressed: () => windowManager.minimize(),
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  color: _raciaMuted,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => windowManager.close(),
                ),
              ],
            ),
          ),
        Expanded(
          child: Scaffold(
            backgroundColor: _raciaBg,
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
                      color: ledColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: ledColor.withValues(alpha: 0.7),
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
                        const Text(
                          'Радиочат',
                          style: TextStyle(
                            color: _raciaText,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          deviceSubtitle,
                          style: const TextStyle(
                            color: _raciaMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              backgroundColor: _raciaBar,
              actions: [
                IconButton(
                  visualDensity:
                      const VisualDensity(horizontal: -4, vertical: -4),
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 36),
                  icon: SvgIcon(
                    controller.soundEnabled ? 'bell-ring' : 'bell-off',
                    size: 20,
                    color: _raciaMuted,
                  ),
                  onPressed: controller.toggleSound,
                  tooltip: controller.soundEnabled
                      ? 'Выключить звук'
                      : 'Включить звук',
                  color: _raciaMuted,
                ),
                PopupMenuButton<_MenuAction>(
                  icon: const Icon(
                    Icons.more_vert,
                    size: 20,
                    color: _raciaMuted,
                  ),
                  tooltip: 'Меню',
                  // Фон меню — тёмный, как весь экран «Рации»: иначе в светлой
                  // теме системы меню белое, а светлые иконки на нём не видно.
                  color: _raciaBar,
                  onSelected: _onMenuSelected,
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: _MenuAction.rename,
                      child: Row(
                        children: [
                          SvgIcon('rename', size: 20, color: _raciaText),
                          const SizedBox(width: 12),
                          const Text(
                            'Изменить имя',
                            style: TextStyle(color: _raciaText),
                          ),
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
                            color: _raciaText,
                          ),
                          const SizedBox(width: 12),
                          const Text(
                            'Дизайн',
                            style: TextStyle(color: _raciaText),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: _MenuAction.info,
                      child: Row(
                        children: [
                          SvgIcon('info', size: 20, color: _raciaText),
                          const SizedBox(width: 12),
                          const Text(
                            'О приложении',
                            style: TextStyle(color: _raciaText),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: _MenuAction.exit,
                      child: Row(
                        children: [
                          SvgIcon('exit', size: 20, color: _raciaText),
                          const SizedBox(width: 12),
                          const Text(
                            'Выйти',
                            style: TextStyle(color: _raciaText),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            body: Column(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  color: _raciaLcd,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: ledColor,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: ledColor.withValues(alpha: 0.6),
                                  blurRadius: 5,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              channelText,
                              style: TextStyle(
                                color: stripColor,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'monospace',
                                letterSpacing: 1,
                                fontSize: 13,
                              ),
                            ),
                          ),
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
                                minimumSize: const Size(0, 32),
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
                        'WiFi: ${controller.currentWifiName} • ${controller.myName}',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: _raciaMuted,
                        ),
                      ),
                      if (controller.notificationsDenied)
                        const Text(
                          'Уведомления запрещены: в фоне сообщения не видны',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.red,
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: messages.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.cell_tower,
                                size: 64,
                                color: _raciaMuted,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                isConnected ? 'ЭФИР ПУСТ' : 'НЕТ ПОДКЛЮЧЕНИЯ',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 2,
                                  color: _raciaMuted,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                isConnected
                                    ? 'Отправьте первое сообщение в эфир'
                                    : 'Подключитесь к УПТС-РК1',
                                textAlign: TextAlign.center,
                                style:
                                    const TextStyle(color: _raciaMuted),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          controller: scrollController,
                          reverse: true,
                          itemCount: messages.length,
                          itemBuilder: (context, index) {
                            // Список перевёрнут: index 0 — последнее сообщение.
                            final i = messages.length - 1 - index;
                            final msg = messages[i];
                            final prev = i > 0 ? messages[i - 1] : null;
                            final dayChanged = prev == null ||
                                !isSameDay(prev.timestamp, msg.timestamp);

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (dayChanged)
                                  _buildDayDivider(
                                      formatDay(msg.timestamp)),
                                // Служебное уведомление платы — строкой-логом.
                                if (msg.isSystem)
                                  _buildSystemLine(msg)
                                else
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14),
                                    child: _buildLogRow(msg),
                                  ),
                              ],
                            );
                          },
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: textController,
                          focusNode: inputFocusNode,
                          enabled: isConnected,
                          minLines: 1,
                          maxLines: 4,
                          // Сообщение — одна строка, как в «Эфире».
                          inputFormatters: [
                            FilteringTextInputFormatter.deny(RegExp(r'[\r\n]')),
                          ],
                          maxLength: controller.maxMessageLength,
                          maxLengthEnforcement: MaxLengthEnforcement.enforced,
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
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            color: _raciaText,
                            fontSize: 14,
                          ),
                          decoration: InputDecoration(
                            hintText: isConnected
                                ? 'Сообщение в эфир...'
                                : 'Нет связи с УПТС-РК1',
                            hintStyle:
                                const TextStyle(color: _raciaMuted),
                            filled: true,
                            fillColor: _raciaLcd,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6),
                              borderSide: const BorderSide(
                                  color: _raciaFieldBorder),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6),
                              borderSide: const BorderSide(
                                  color: _raciaFieldBorder),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6),
                              borderSide:
                                  const BorderSide(color: _raciaAmber),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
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
                                  style: const TextStyle(
                                      fontSize: 11, color: _raciaMuted),
                                );
                              },
                            ),
                          ),
                          // A chat send is not the end of editing. The default
                          // send action unfocuses the field before onSubmitted.
                          onEditingComplete: textController.clearComposing,
                          onSubmitted: (_) => send(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _buildSendButton(),
                    ],
                  ),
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

/// Пункты меню ⋮ в шапке: имя, «О приложении», выход.
enum _MenuAction { rename, design, info, exit }

