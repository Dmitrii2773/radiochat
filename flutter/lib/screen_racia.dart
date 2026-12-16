import 'package:flutter/material.dart';

import 'chat_controller_contract.dart';
import 'chat_screen_base.dart';
import 'chat_widgets.dart';
import 'l10n/l10n.dart';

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

  /// Статус доставки своего сообщения — текстовыми знаками в строке лога:
  /// отправляется — « ✓», доставлено — « ✓✓», не доставлено — « ✕» красным.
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
    final name = msg.isMe ? context.l10n.me : msg.from.toUpperCase();
    final color = msg.isMe ? _raciaOwn : _raciaText;
    // Время и имя — обычным текстом, выделяемым сделан только
    // текст сообщения: копируется он один, без префикса лога.
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text.rich(
            TextSpan(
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
              ],
            ),
          ),
          Flexible(
            child: SelectableText(
              msg.text,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                color: color,
              ),
            ),
          ),
          if (msg.isMe) Text.rich(_buildStatusSuffix(msg)),
        ],
      ),
    );
    if (msg.isMe && msg.status == MessageStatus.failed) {
      return Tooltip(
        message: context.l10n.deviceNotConfirmed,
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
      tooltip = context.l10n.noLink;
    } else if (channelBusy) {
      bg = _raciaDisabled;
      tooltip = context.l10n.channelBusy;
    } else {
      bg = _raciaAmber;
      tooltip = context.l10n.send;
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

  Future<void> _onMenuSelected(MenuAction action) =>
      handleMenuAction(context, action,
          onRename: showChangeNameDialog, onExit: confirmExit);


  // ============================
  // Build
  // ============================

  @override
  Widget build(BuildContext context) {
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

    // LCD-полоса: при связи показывает СВОБОДЕН/ЗАНЯТ, иначе — статус
    // подключения. Янтарный — только занятый канал. Частоты и номера
    // канала здесь нет: канал ровно один, а частоту приложение с рации
    // не считывает.
    final channelBusy = controller.channelBusy;
    final isChannelState =
        controller.connectionStatus == ConnectionStatus.connected;
    final channelText = isChannelState
        ? (channelBusy ? context.l10n.channelBusyCaps : context.l10n.channelFreeCaps)
        : status.text;
    Color stripColor = statusColor;
    if (isChannelState && channelBusy) stripColor = _raciaAmberBright;
    final channelFree = isChannelState && !channelBusy;
    final ledColor = channelFree ? _raciaGreenBright : stripColor;

    final body = Column(
      children: [
        if (widget.isLinux)
          const LinuxTitleBar(
            backgroundColor: _raciaBar,
            textColor: _raciaText,
            iconColor: _raciaMuted,
          ),
        Expanded(
          child: Scaffold(
            backgroundColor: _raciaBg,
            appBar: AppBar(
              automaticallyImplyLeading: false,
              centerTitle: false,
              titleSpacing: 12,
              title: ChatHeaderTitle(
                dotColor: ledColor,
                deviceIp: controller.deviceIp,
                titleColor: _raciaText,
                subtitleColor: _raciaMuted,
              ),
              backgroundColor: _raciaBar,
              actions: [
                SoundButton(
                  controller: controller,
                  color: _raciaMuted,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 36),
                  visualDensity:
                      const VisualDensity(horizontal: -4, vertical: -4),
                ),
                ChatMenu(
                  actions: const [
                    MenuAction.rename,
                    MenuAction.design,
                    MenuAction.language,
                    MenuAction.info,
                    MenuAction.exit,
                  ],
                  onSelected: _onMenuSelected,
                  iconColor: _raciaMuted,
                  itemIconColor: _raciaText,
                  itemTextStyle: const TextStyle(color: _raciaText),
                  menuColor: _raciaBar,
                ),
              ],
            ),
            body: Column(
              children: [
                ChannelStrip(
                  controller: controller,
                  channelText: channelText,
                  channelTextStyle: TextStyle(
                    color: stripColor,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                    letterSpacing: 1,
                    fontSize: 13,
                  ),
                  dotColor: ledColor,
                  reconnectColor: stripColor,
                  warningColor: Colors.red,
                  backgroundColor: _raciaLcd,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 12),
                  wifiText:
                      'Wi-Fi: ${controller.currentWifiName} • ${controller.myName}',
                  wifiStyle: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    color: _raciaMuted,
                  ),
                  reconnectMinimumSize: const Size(0, 32),
                ),
                Expanded(
                  child: ChatMessageList(
                    messages: messages,
                    scrollController: scrollController,
                    emptyState: EmptyChatState(
                      icon: Icons.cell_tower,
                      title: isConnected ? context.l10n.airEmptyCaps : context.l10n.noConnectionCaps,
                      subtitle: isConnected
                          ? context.l10n.sendFirstAir
                          : context.l10n.connectToDevice,
                      iconColor: _raciaMuted,
                      titleStyle: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 2,
                        color: _raciaMuted,
                      ),
                      subtitleStyle:
                          const TextStyle(color: _raciaMuted),
                    ),
                    itemBuilder: (context, msg, prev, dayChanged) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (dayChanged)
                            DayDivider(
                              text: formatDay(msg.timestamp),
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                letterSpacing: 3,
                                color: _raciaMuted,
                              ),
                              padding: const EdgeInsets.only(
                                  top: 8, bottom: 6),
                              uppercase: true,
                            ),
                          // Служебное уведомление платы — строкой-логом.
                          if (msg.isSystem)
                            SystemLine(
                              text: msg.text,
                              decorated: true,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                color: _raciaAmberBright,
                              ),
                              padding: const EdgeInsets.symmetric(
                                  vertical: 4),
                            )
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
                MessageComposer(
                  textController: textController,
                  focusNode: inputFocusNode,
                  enabled: isConnected,
                  maxLength: controller.maxMessageLength,
                  textStyle: const TextStyle(
                    fontFamily: 'monospace',
                    color: _raciaText,
                    fontSize: 14,
                  ),
                  decoration: InputDecoration(
                    hintText: isConnected
                        ? context.l10n.inputHintAir
                        : context.l10n.noLink,
                    hintStyle: const TextStyle(color: _raciaMuted),
                    filled: true,
                    fillColor: _raciaLcd,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide:
                          const BorderSide(color: _raciaFieldBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide:
                          const BorderSide(color: _raciaFieldBorder),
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
                  onSend: send,
                  sendButton: _buildSendButton(),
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
