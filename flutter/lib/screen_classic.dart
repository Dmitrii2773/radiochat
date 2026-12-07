import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';
import 'app_color.dart';
import 'app_design.dart';
import 'chat_controller_contract.dart';
import 'chat_screen_base.dart';
import 'info_dialog.dart';
import 'svg_icon.dart';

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
    switch (msg.status) {
      case MessageStatus.sending:
        return Icon(
          Icons.schedule,
          size: 12,
          color: scheme.onSurfaceVariant,
        );
      case MessageStatus.delivered:
        return Icon(
          Icons.done,
          size: 12,
          color: scheme.onSurfaceVariant,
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
    IconData statusIcon = Icons.wifi_off;

    switch (controller.connectionStatus) {
      case ConnectionStatus.disconnected:
        statusText = controller.networkHint.isNotEmpty
            ? controller.networkHint
            : 'Нет подключения';
        statusColor = Colors.red;
        statusIcon = Icons.wifi_off;
        break;
      case ConnectionStatus.connecting:
        statusText = 'Подключение к УПТС-РК1...';
        statusColor = Colors.orange;
        statusIcon = Icons.wifi_find;
        break;
      case ConnectionStatus.connected:
        statusText = controller.channelBusy
            ? 'Канал занят'
            : 'Подключено к УПТС-РК1';
        statusColor = controller.channelBusy ? Colors.orange : Colors.green;
        statusIcon = Icons.wifi;
        break;
      case ConnectionStatus.error:
        statusText = controller.connectionError;
        statusColor = Colors.red;
        statusIcon = Icons.error;
        break;
    }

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
              centerTitle: false,
              titleSpacing: 0,
              leading: InfoButton(color: appColor.onBar.withValues(alpha: 0.6)),
              title: SizedBox(
                width: double.infinity,
                child: Text(
                  'Радиочат',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: appColor.onBar),
                ),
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
                IconButton(
                  visualDensity:
                      const VisualDensity(horizontal: -4, vertical: -4),
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 36),
                  icon: SvgIcon(
                    'theme',
                    size: 20,
                    color: appColor.onBar.withValues(alpha: 0.7),
                  ),
                  onPressed: () => showColorDialog(context),
                  tooltip: 'Цвет приложения',
                  color: appColor.onBar.withValues(alpha: 0.7),
                ),
                IconButton(
                  visualDensity:
                      const VisualDensity(horizontal: -4, vertical: -4),
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 36),
                  icon: SvgIcon(
                    'design',
                    size: 20,
                    color: appColor.onBar.withValues(alpha: 0.7),
                  ),
                  onPressed: () => showDesignDialog(context),
                  tooltip: 'Дизайн',
                  color: appColor.onBar.withValues(alpha: 0.7),
                ),
                IconButton(
                  visualDensity:
                      const VisualDensity(horizontal: -4, vertical: -4),
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 36),
                  icon: SvgIcon(
                    'rename',
                    size: 20,
                    color: appColor.onBar.withValues(alpha: 0.7),
                  ),
                  onPressed: showChangeNameDialog,
                  tooltip: 'Изменить имя',
                  color: appColor.onBar.withValues(alpha: 0.7),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: IconButton(
                    visualDensity:
                        const VisualDensity(horizontal: -4, vertical: -4),
                    iconSize: 20,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 36),
                    icon: SvgIcon(
                      'exit',
                      size: 20,
                      color: appColor.onBar.withValues(alpha: 0.7),
                    ),
                    onPressed: confirmExit,
                    tooltip: 'Выйти',
                    color: appColor.onBar.withValues(alpha: 0.7),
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
                              'WiFi: ${controller.currentWifiName} • IP: ${controller.deviceIp}',
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            if (isConnected)
                              Text(
                                'Ваше имя: ${controller.myName}',
                                style: TextStyle(
                                  fontSize: 11,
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
                      ),
                      if (controller.connectionStatus ==
                              ConnectionStatus.error ||
                          controller.connectionStatus ==
                              ConnectionStatus.disconnected)
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: statusColor,
                            side: BorderSide(color: statusColor),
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
                                    color: statusColor,
                                  ),
                                )
                              : const Text('Подключить'),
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
                                isConnected
                                    ? Icons.chat_bubble_outline
                                    : statusIcon,
                                size: 64,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                isConnected
                                    ? 'Нет сообщений\nОтправьте первое сообщение'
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
                          itemBuilder: (context, index) {
                            final msg = messages[messages.length - 1 - index];
                            if (msg.isSystem) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                    vertical: 6, horizontal: 12),
                                child: Text(
                                  msg.text,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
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
                                        Text(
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
                                              _buildStatusIcon(msg, scheme),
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
                Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Row(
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
                          buildCounter: (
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
                          textInputAction: TextInputAction.send,
                          keyboardType: TextInputType.text,
                          decoration: InputDecoration(
                            hintText: isConnected
                                ? 'Введите сообщение...'
                                : 'Нет связи с УПТС-РК1',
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
                          // A chat send is not the end of editing. The default
                          // send action unfocuses the field before onSubmitted.
                          onEditingComplete: textController.clearComposing,
                          onSubmitted: (_) => send(),
                        ),
                      ),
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
