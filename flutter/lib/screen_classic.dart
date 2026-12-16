import 'package:flutter/material.dart';

import 'app_color.dart';
import 'app_design.dart';
import 'app_language.dart';
import 'chat_controller_contract.dart';
import 'chat_screen_base.dart';
import 'chat_widgets.dart';
import 'info_dialog.dart';
import 'l10n/l10n.dart';

class ClassicScreen extends StatefulWidget {
  final bool isLinux;
  final ChatControllerContract Function()? controllerFactory;

  /// Общий контроллер и черновик из [ChatHome]: переживают смену дизайна.
  /// Если заданы, экран их не инициализирует и не уничтожает.
  final ChatControllerContract? sharedController;
  final TextEditingController? sharedDraft;

  const ClassicScreen({
    super.key,
    required this.isLinux,
    this.controllerFactory,
    this.sharedController,
    this.sharedDraft,
  });

  @override
  State<ClassicScreen> createState() => _ClassicScreenState();
}

class _ClassicScreenState extends State<ClassicScreen>
    with WidgetsBindingObserver, ChatScreenBase<ClassicScreen> {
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
      connectedBusyText: context.l10n.channelBusy,
      connectedBusyColor: Colors.orange,
    );
    final statusText = status.text;
    final statusColor = status.color;
    IconData statusIcon;
    switch (controller.connectionStatus) {
      case ConnectionStatus.disconnected:
        statusIcon = Icons.wifi_off;
        break;
      case ConnectionStatus.connecting:
        statusIcon = Icons.wifi_find;
        break;
      case ConnectionStatus.connected:
        statusIcon = Icons.wifi;
        break;
      case ConnectionStatus.error:
        statusIcon = Icons.error;
        break;
    }

    const headerConstraints =
        BoxConstraints(minWidth: 28, minHeight: 36);
    const headerDensity = VisualDensity(horizontal: -4, vertical: -4);
    final headerColor = appColor.onBar.withValues(alpha: 0.7);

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
              centerTitle: false,
              titleSpacing: 0,
              leading:
                  InfoButton(color: appColor.onBar.withValues(alpha: 0.6)),
              title: SizedBox(
                width: double.infinity,
                child: Text(
                  context.l10n.appTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: appColor.onBar),
                ),
              ),
              backgroundColor: appColor.barColor,
              actions: [
                SoundButton(
                  controller: controller,
                  color: headerColor,
                  constraints: headerConstraints,
                  visualDensity: headerDensity,
                ),
                HeaderIconButton(
                  icon: 'theme',
                  color: headerColor,
                  onPressed: () => showColorDialog(context),
                  tooltip: context.l10n.appColor,
                  constraints: headerConstraints,
                  visualDensity: headerDensity,
                ),
                HeaderIconButton(
                  icon: 'design',
                  color: headerColor,
                  onPressed: () => showDesignDialog(context),
                  tooltip: context.l10n.design,
                  constraints: headerConstraints,
                  visualDensity: headerDensity,
                ),
                HeaderIconButton(
                  icon: 'rename',
                  color: headerColor,
                  onPressed: showChangeNameDialog,
                  tooltip: context.l10n.changeName,
                  constraints: headerConstraints,
                  visualDensity: headerDensity,
                ),
                HeaderIconButton(
                  icon: 'language',
                  color: headerColor,
                  onPressed: () => showLanguageDialog(context),
                  tooltip: 'Язык / Language',
                  constraints: headerConstraints,
                  visualDensity: headerDensity,
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: HeaderIconButton(
                    icon: 'exit',
                    color: headerColor,
                    onPressed: confirmExit,
                    tooltip: context.l10n.exit,
                    constraints: headerConstraints,
                    visualDensity: headerDensity,
                  ),
                ),
              ],
            ),
            body: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  color: statusColor.withAlpha(26),
                  child: Row(
                    children: [
                      Icon(statusIcon, color: statusColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              statusText,
                              style: TextStyle(
                                color: statusColor,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Wi-Fi: ${controller.currentWifiName} • IP: ${controller.deviceIp}',
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            if (isConnected)
                              Text(
                                context.l10n.yourName(controller.myName),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            if (controller.notificationsDenied)
                              NotificationsDeniedWarning(
                                color: scheme.error,
                              ),
                          ],
                        ),
                      ),
                      if (controller.connectionStatus ==
                              ConnectionStatus.error ||
                          controller.connectionStatus ==
                              ConnectionStatus.disconnected)
                        ReconnectButton(
                          controller: controller,
                          color: statusColor,
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: ChatMessageList(
                    messages: messages,
                    scrollController: scrollController,
                    emptyState: EmptyChatState(
                      icon: isConnected
                          ? Icons.chat_bubble_outline
                          : statusIcon,
                      title: isConnected
                          ? context.l10n.noMessagesClassic
                          : context.l10n.connectToDevice,
                      iconColor: scheme.onSurfaceVariant,
                      titleStyle:
                          TextStyle(color: scheme.onSurfaceVariant),
                    ),
                    itemBuilder: (context, msg, prev, dayChanged) {
                      if (msg.isSystem) {
                        return SystemLine(
                          text: msg.text,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                          padding: const EdgeInsets.symmetric(
                              vertical: 6, horizontal: 12),
                        );
                      }
                      return Container(
                        padding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 12),
                        alignment: msg.isMe
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Column(
                          crossAxisAlignment: msg.isMe
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          children: [
                            Text(
                              msg.from,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: msg.isMe
                                    ? scheme.primary
                                    : scheme.tertiary,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.of(context).size.width *
                                        0.75,
                              ),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: msg.isMe
                                    ? scheme.primaryContainer
                                    : scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  SelectableText(
                                    msg.text,
                                    style: TextStyle(
                                      color: msg.isMe
                                          ? scheme.onPrimaryContainer
                                          : scheme.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.end,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        formatTime(msg.timestamp),
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                      if (msg.isMe) ...[
                                        const SizedBox(width: 4),
                                        StatusIcon(
                                          message: msg,
                                          color: scheme.onSurfaceVariant,
                                          errorColor: scheme.error,
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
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
                        ? context.l10n.inputHintClassic
                        : context.l10n.noLink,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.send, size: 20),
                      onPressed: isConnected ? send : null,
                    ),
                  ),
                  onSend: send,
                  counterBuilder: (
                    context, {
                    required currentLength,
                    required isFocused,
                    maxLength,
                  }) {
                    return Text(
                      '${textController.text.characters.length}/$maxLength',
                      style: const TextStyle(fontSize: 11),
                    );
                  },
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
