import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';
import 'app_color.dart';
import 'app_design.dart';
import 'chat_controller_contract.dart';
import 'chat_screen_base.dart';
import 'info_dialog.dart';
import 'svg_icon.dart';

class MinimalScreen extends StatefulWidget {
  final bool isLinux;
  final ChatControllerContract Function()? controllerFactory;

  /// Общий контроллер и черновик из [ChatHome]: переживают смену дизайна.
  /// Если заданы, экран их не инициализирует и не уничтожает.
  final ChatControllerContract? sharedController;
  final TextEditingController? sharedDraft;

  const MinimalScreen({
    super.key,
    required this.isLinux,
    this.controllerFactory,
    this.sharedController,
    this.sharedDraft,
  });

  @override
  State<MinimalScreen> createState() => _MinimalScreenState();
}

class _MinimalScreenState extends State<MinimalScreen>
    with WidgetsBindingObserver, ChatScreenBase<MinimalScreen> {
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

  Widget _buildStatusIcon(Message msg, ColorScheme scheme) {
    // Галочки статуса — только на своих сообщениях, приглушённым цветом.
    final color = scheme.onSurfaceVariant;
    switch (msg.status) {
      case MessageStatus.sending:
        return Icon(
          Icons.schedule,
          size: 12,
          color: color,
        );
      case MessageStatus.delivered:
        return Icon(
          Icons.done_all,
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

  /// Разделитель дней: просто центрированная приглушённая подпись.
  Widget _buildDayDivider(String text, ColorScheme scheme) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
    );
  }

  /// Служебное уведомление платы: центрированная приглушённая строка,
  /// без подложки и пузырей.
  Widget _buildSystemLine(Message msg, ColorScheme scheme) {
    return Text(
      msg.text,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
    );
  }

  /// Строка сообщения: имя и время мелким капсом, текст — обычным.
  /// Без пузырей и аватаров; свои сообщения — справа, с галочками статуса.
  Widget _buildMessageRow(Message msg, ColorScheme scheme) {
    final name = msg.isMe ? 'Я' : msg.from.toUpperCase();
    return Column(
      crossAxisAlignment:
          msg.isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$name  ${formatTime(msg.timestamp)}',
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 1,
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (msg.isMe) ...[
              const SizedBox(width: 4),
              _buildStatusIcon(msg, scheme),
            ],
          ],
        ),
        const SizedBox(height: 2),
        Text(
          msg.text,
          textAlign: msg.isMe ? TextAlign.right : TextAlign.left,
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: 15,
          ),
        ),
      ],
    );
  }

  /// Маленькая круглая контурная кнопка отправки: при занятом канале
  /// или без связи неактивна и серая.
  Widget _buildSendButton(ColorScheme scheme) {
    final channelBusy = controller.channelBusy;
    final isConnected = controller.isConnected;
    final enabled = isConnected && !channelBusy;
    final String tooltip;
    if (!isConnected) {
      tooltip = 'Нет связи с УПТС-РК1';
    } else if (channelBusy) {
      tooltip = 'Канал занят';
    } else {
      tooltip = 'Отправить';
    }
    final color = enabled ? scheme.primary : scheme.onSurfaceVariant;
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 38,
        height: 38,
        child: Material(
          color: Colors.transparent,
          shape: CircleBorder(side: BorderSide(color: color, width: 1.5)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            // При занятом канале нажатие проходит ради команд BCL.
            onTap: isConnected ? send : null,
            customBorder: const CircleBorder(),
            child: Icon(Icons.send, color: color, size: 18),
          ),
        ),
      ),
    );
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
        await showChangeNameDialog();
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
    final scheme = Theme.of(context).colorScheme;
    final appColor = AppColor.current.value;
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

    // Строка статуса: при связи — только СВОБОДЕН/ЗАНЯТ. Без частоты
    // и без номера канала: канал один, а частоту приложение не знает.
    final channelBusy = controller.channelBusy;
    final isChannelState =
        controller.connectionStatus == ConnectionStatus.connected;
    final statusLineText = isChannelState
        ? (channelBusy ? 'Канал занят' : 'Канал свободен')
        : statusText;
    final Color statusDotColor;
    if (isChannelState) {
      statusDotColor =
          channelBusy ? Colors.amber : const Color(0xFF43A047);
    } else {
      statusDotColor = statusColor;
    }
    final channelFree = isChannelState && !channelBusy;
    final deviceIp = controller.deviceIp;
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
                      color: channelFree
                          ? const Color(0xFF69F0AE)
                          : statusDotColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: (channelFree
                                  ? const Color(0xFF69F0AE)
                                  : statusDotColor)
                              .withValues(alpha: 0.7),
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
                  visualDensity:
                      const VisualDensity(horizontal: -4, vertical: -4),
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 36),
                  icon: SvgIcon(
                    controller.soundEnabled ? 'bell-ring' : 'bell-off',
                    size: 20,
                    color: appColor.onBar.withValues(alpha: 0.7),
                  ),
                  onPressed: controller.toggleSound,
                  tooltip: controller.soundEnabled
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
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: scheme.outlineVariant),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: statusDotColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              statusLineText,
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (controller.connectionStatus ==
                                  ConnectionStatus.error ||
                              controller.connectionStatus ==
                                  ConnectionStatus.disconnected)
                            TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: scheme.primary,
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
                                        color: scheme.primary,
                                      ),
                                    )
                                  : const Text('Подключить'),
                            ),
                        ],
                      ),
                      if (controller.notificationsDenied)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'Уведомления запрещены: в фоне сообщения не видны',
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.error,
                            ),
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
                                  Padding(
                                    padding: const EdgeInsets.only(
                                        top: 8, bottom: 6),
                                    child: Center(
                                      child: _buildDayDivider(
                                          formatDay(msg.timestamp), scheme),
                                    ),
                                  ),
                                // Служебное уведомление — приглушённой строкой.
                                if (msg.isSystem)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                        top: 8, bottom: 4),
                                    child: Center(
                                        child: _buildSystemLine(msg, scheme)),
                                  )
                                else
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 6,
                                    ),
                                    child: _buildMessageRow(msg, scheme),
                                  ),
                              ],
                            );
                          },
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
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
                          decoration: InputDecoration(
                            hintText: isConnected
                                ? 'Сообщение...'
                                : 'Нет связи с УПТС-РК1',
                            border: UnderlineInputBorder(
                              borderSide:
                                  BorderSide(color: scheme.outlineVariant),
                            ),
                            enabledBorder: UnderlineInputBorder(
                              borderSide:
                                  BorderSide(color: scheme.outlineVariant),
                            ),
                            focusedBorder: UnderlineInputBorder(
                              borderSide: BorderSide(
                                color: scheme.primary,
                                width: 1.5,
                              ),
                            ),
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 10),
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
                          // A chat send is not the end of editing. The default
                          // send action unfocuses the field before onSubmitted.
                          onEditingComplete: textController.clearComposing,
                          onSubmitted: (_) => send(),
                        ),
                      ),
                      const SizedBox(width: 12),
                      _buildSendButton(scheme),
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

/// Пункты меню ⋮ в шапке: цвет, имя, «О приложении», выход.
enum _MenuAction { color, design, rename, info, exit }
