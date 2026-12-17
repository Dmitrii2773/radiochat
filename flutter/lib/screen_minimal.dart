import 'package:flutter/material.dart';

import 'app_color.dart';
import 'chat_controller_contract.dart';
import 'chat_screen_base.dart';
import 'chat_widgets.dart';
import 'l10n/l10n.dart';

class MinimalScreen extends StatefulWidget {
  final bool isLinux;
  final ChatControllerContract Function()? controllerFactory;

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

  // ============================
  // UI helpers
  // ============================

  /// Строка сообщения: имя и время мелким капсом, текст — обычным.
  /// Без пузырей и аватаров; свои сообщения — справа, с галочками статуса.
  Widget _buildMessageRow(Message msg, ColorScheme scheme) {
    final name = msg.isMe ? context.l10n.me : msg.from.toUpperCase();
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
              StatusIcon(
                message: msg,
                color: scheme.onSurfaceVariant,
                deliveredIcon: Icons.done_all,
                errorColor: scheme.error,
              ),
            ],
          ],
        ),
        const SizedBox(height: 2),
        SelectableText(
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

  /// Маленькая круглая контурная кнопка отправки: неактивна только
  /// без связи (`onTap: isConnected ? send : null`); при занятом
  /// канале активна, `enabled` управляет только цветом.
  Widget _buildSendButton(ColorScheme scheme) {
    final channelBusy = controller.channelBusy;
    final isConnected = controller.isConnected;
    final enabled = isConnected && !channelBusy;
    final String tooltip;
    if (!isConnected) {
      tooltip = context.l10n.noLink;
    } else if (channelBusy) {
      tooltip = context.l10n.channelBusy;
    } else {
      tooltip = context.l10n.send;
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

  Future<void> _onMenuSelected(MenuAction action) =>
      handleMenuAction(context, action,
          onRename: showChangeNameDialog, onExit: confirmExit);


  // ============================
  // Build
  // ============================

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final appColor = AppColor.current.value;
    final isConnected = controller.isConnected;
    final messages = controller.messages;

    final status = connectionStatusLabel(
      controller,
      disconnected: Colors.red,
      connecting: Colors.orange,
      connected: Colors.green,
      error: Colors.red,
    );
    final statusColor = status.color;

    // Строка статуса: при связи — «Канал занят» / «Канал свободен».
    // Без частоты и без номера канала: канал один, а частоту
    // приложение не знает.
    final channelBusy = controller.channelBusy;
    final isChannelState =
        controller.connectionStatus == ConnectionStatus.connected;
    final statusLineText = isChannelState
        ? (channelBusy ? context.l10n.channelBusy : context.l10n.channelFree)
        : status.text;
    final Color statusDotColor;
    if (isChannelState) {
      statusDotColor =
          channelBusy ? Colors.amber : const Color(0xFF43A047);
    } else {
      statusDotColor = statusColor;
    }
    final channelFree = isChannelState && !channelBusy;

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
                dotColor: channelFree
                    ? const Color(0xFF69F0AE)
                    : statusDotColor,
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
                      const BoxConstraints(minWidth: 28, minHeight: 36),
                  visualDensity:
                      const VisualDensity(horizontal: -4, vertical: -4),
                ),
                ChatMenu(
                  actions: const [
                    MenuAction.color,
                    MenuAction.design,
                    MenuAction.rename,
                    MenuAction.language,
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
                  channelText: statusLineText,
                  channelTextStyle: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                  dotColor: statusDotColor,
                  reconnectColor: scheme.primary,
                  warningColor: scheme.error,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: scheme.outlineVariant),
                    ),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  dotGlow: false,
                  reconnectSide: false,
                  reconnectMinimumSize: const Size(0, 32),
                  warningPadding: const EdgeInsets.only(top: 4),
                ),
                Expanded(
                  child: ChatMessageList(
                    messages: messages,
                    scrollController: scrollController,
                    emptyState: EmptyChatState(
                      icon: Icons.cell_tower,
                      title:
                          isConnected ? context.l10n.airEmpty : context.l10n.noConnection,
                      iconColor: scheme.onSurfaceVariant,
                      titleStyle: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    itemBuilder: (context, msg, prev, dayChanged) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (dayChanged)
                            DayDivider(
                              text: formatDay(msg.timestamp),
                              style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant),
                              padding: const EdgeInsets.only(
                                  top: 8, bottom: 6),
                            ),
                          // Служебное уведомление — приглушённой строкой.
                          if (msg.isSystem)
                            SystemLine(
                              text: msg.text,
                              style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant),
                              padding: const EdgeInsets.only(
                                  top: 8, bottom: 4),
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
                MessageComposer(
                  textController: textController,
                  focusNode: inputFocusNode,
                  enabled: isConnected,
                  maxLength: controller.maxMessageLength,
                  decoration: InputDecoration(
                    hintText: isConnected
                        ? context.l10n.inputHint
                        : context.l10n.noLink,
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
                  onSend: send,
                  sendButton: _buildSendButton(scheme),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  gapWidth: 12,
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
