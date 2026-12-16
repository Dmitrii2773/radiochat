import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import 'app_color.dart';
import 'app_design.dart';
import 'app_language.dart';
import 'chat_controller_contract.dart';
import 'chat_protocol.dart';
import 'chat_screen_base.dart';
import 'info_dialog.dart';
import 'l10n/l10n.dart';
import 'svg_icon.dart';

/// Общие виджеты экранов чата («Эфир», «Классика», «Рация», «Минимал»).
///
/// Раньше каждый экран держал свою копию: Linux-плашку, точку статуса,
/// полосу канала, меню ⋮, кнопку звука, поле ввода, иконку статуса,
/// разделитель дней, системную строку и пустое состояние. Правка в одном
/// месте (например, счётчика) требовала тех же правок в четырёх файлах.
///
/// Виджеты здесь параметризуются стилем — цветами, текстами и отступами —
/// и НЕ меняют внешний вид дизайнов: каждый экран передаёт свои значения,
/// а общая часть (поведение и разметка) живёт один раз.
/// Свою отрисовку сообщений экраны по-прежнему держат сами: пузыри
/// в «Эфире»/«Классике», строки в «Минимале», лог в «Рации».

// ============================
// Меню ⋮
// ============================

/// Пункты меню ⋮ в шапке: цвет, дизайн, имя, «О приложении», выход.
/// Раньше enum определялся трижды — в «Эфире», «Минимале» (один в один)
/// и в «Рации» (без цвета). Теперь один на всех; «Рация» просто не
/// показывает пункт цвета, а «Классика» меню не использует вовсе.
enum MenuAction { color, design, rename, language, info, exit }

extension MenuActionDetails on MenuAction {
  String get iconName {
    switch (this) {
      case MenuAction.color:
        return 'theme';
      case MenuAction.design:
        return 'design';
      case MenuAction.rename:
        return 'rename';
      case MenuAction.language:
        return 'language';
      case MenuAction.info:
        return 'info';
      case MenuAction.exit:
        return 'exit';
    }
  }

  String localizedLabel(AppLocalizations l10n) {
    switch (this) {
      case MenuAction.color:
        return l10n.appColor;
      case MenuAction.design:
        return l10n.design;
      case MenuAction.rename:
        return l10n.changeName;
      case MenuAction.language:
        // Двуязычная подпись при любом языке интерфейса.
        return 'Язык / Language';
      case MenuAction.info:
        return l10n.aboutApp;
      case MenuAction.exit:
        return l10n.exit;
    }
  }
}

/// Меню ⋮ в шапке. Порядок пунктов — как в [actions]:
/// «Эфир»/«Минимал»: цвет, дизайн, имя, о приложении, выход;
/// «Рация»: имя, дизайн, о приложении, выход.
class ChatMenu extends StatelessWidget {
  const ChatMenu({
    super.key,
    required this.actions,
    required this.onSelected,
    required this.iconColor,
    required this.itemIconColor,
    this.itemTextStyle,
    this.menuColor,
  });

  final List<MenuAction> actions;
  final void Function(MenuAction action) onSelected;
  final Color iconColor;
  final Color itemIconColor;
  final TextStyle? itemTextStyle;
  final Color? menuColor;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<MenuAction>(
      icon: Icon(
        Icons.more_vert,
        size: 20,
        color: iconColor,
      ),
      tooltip: context.l10n.menu,
      color: menuColor,
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final action in actions)
          PopupMenuItem(
            value: action,
            child: Row(
              children: [
                SvgIcon(action.iconName, size: 20, color: itemIconColor),
                const SizedBox(width: 12),
                Text(action.localizedLabel(context.l10n), style: itemTextStyle),
              ],
            ),
          ),
      ],
    );
  }
}

/// Общий обработчик пунктов меню: цвет и дизайн — диалогами,
/// имя и выход — колбэками экрана (из миксина), «О приложении» — диалогом.
/// Экран сводится к одной строке:
/// `handleMenuAction(context, action, onRename: showChangeNameDialog, onExit: confirmExit)`.
Future<void> handleMenuAction(
  BuildContext context,
  MenuAction action, {
  required Future<void> Function() onRename,
  required Future<void> Function() onExit,
}) async {
  switch (action) {
    case MenuAction.color:
      await showColorDialog(context);
      break;
    case MenuAction.design:
      await showDesignDialog(context);
      break;
    case MenuAction.rename:
      await onRename();
      break;
    case MenuAction.language:
      await showLanguageDialog(context);
      break;
    case MenuAction.info:
      await showInfoDialog(context);
      break;
    case MenuAction.exit:
      await onExit();
      break;
  }
}

// ============================
// Шапка: кнопки, плашка Linux, заголовок
// ============================

/// Кнопка-иконка в шапке (SVG из assets/icons).
/// «Классика» держит так цвет, дизайн, имя и выход; звук — через
/// [SoundButton] на той же основе.
class HeaderIconButton extends StatelessWidget {
  const HeaderIconButton({
    super.key,
    required this.icon,
    required this.color,
    required this.onPressed,
    required this.tooltip,
    this.constraints,
    this.visualDensity,
  });

  final String icon;
  final Color color;
  final VoidCallback? onPressed;
  final String tooltip;
  final BoxConstraints? constraints;
  final VisualDensity? visualDensity;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      visualDensity: visualDensity,
      iconSize: 20,
      padding: EdgeInsets.zero,
      constraints: constraints,
      icon: SvgIcon(icon, size: 20, color: color),
      onPressed: onPressed,
      tooltip: tooltip,
      color: color,
    );
  }
}

class SoundButton extends StatelessWidget {
  const SoundButton({
    super.key,
    required this.controller,
    required this.color,
    this.constraints,
    this.visualDensity,
  });

  final ChatControllerContract controller;
  final Color color;
  final BoxConstraints? constraints;
  final VisualDensity? visualDensity;

  @override
  Widget build(BuildContext context) {
    return HeaderIconButton(
      icon: controller.soundEnabled ? 'bell-ring' : 'bell-off',
      color: color,
      onPressed: controller.toggleSound,
      tooltip:
          controller.soundEnabled ? context.l10n.soundOff : context.l10n.soundOn,
      constraints: constraints,
      visualDensity: visualDensity,
    );
  }
}

/// Плашка окна на Linux: «Radiochat Core» + свернуть/закрыть.
/// Цвета — параметрами: «Классика»/«Эфир»/«Минимал» берут цвета
/// `ColorScheme` и следуют теме, включая тёмную; «Рация» — свои тёмные.
class LinuxTitleBar extends StatelessWidget {
  const LinuxTitleBar({
    super.key,
    required this.backgroundColor,
    required this.textColor,
    required this.iconColor,
  });

  final Color backgroundColor;
  final Color textColor;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 32,
      color: backgroundColor,
      child: Row(
        children: [
          Expanded(
            child: DragToMoveArea(
              child: Container(
                padding: const EdgeInsets.only(left: 12),
                alignment: Alignment.centerLeft,
                child: Text(
                  context.l10n.appTitle,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            padding: EdgeInsets.zero,
            color: iconColor,
            icon: const Icon(Icons.minimize, size: 16),
            onPressed: () => windowManager.minimize(),
          ),
          IconButton(
            padding: EdgeInsets.zero,
            color: iconColor,
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => windowManager.close(),
          ),
        ],
      ),
    );
  }
}

/// Точка статуса: кружок со свечением.
class StatusDot extends StatelessWidget {
  const StatusDot({
    super.key,
    required this.color,
    this.size = 9,
    this.glow = true,
    this.glowBlur = 6,
    this.glowAlpha = 0.7,
  });

  final Color color;
  final double size;
  final bool glow;
  final double glowBlur;
  final double glowAlpha;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: glow
            ? [
                BoxShadow(
                  color: color.withValues(alpha: glowAlpha),
                  blurRadius: glowBlur,
                ),
              ]
            : null,
      ),
    );
  }
}

/// Заголовок шапки: точка статуса + «Радиочат» + «УПТС-РК1»
/// (при известном IP — «УПТС-РК1 • IP»).
/// «Классика» заголовок не использует: у неё название по центру.
class ChatHeaderTitle extends StatelessWidget {
  const ChatHeaderTitle({
    super.key,
    required this.dotColor,
    required this.deviceIp,
    required this.titleColor,
    required this.subtitleColor,
  });

  final Color dotColor;
  final String deviceIp;
  final Color titleColor;
  final Color subtitleColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        StatusDot(color: dotColor),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.l10n.appTitle,
                style: TextStyle(
                  color: titleColor,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                deviceIp.isEmpty
                    ? context.l10n.deviceName
                    : '${context.l10n.deviceName} • $deviceIp',
                style: TextStyle(
                  color: subtitleColor,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ============================
// Статус подключения и полоса канала
// ============================

/// Текст и цвет статуса подключения по состоянию контроллера.
/// Текст `connected` («Подключено к УПТС-РК1») — только в «Классике»;
/// в остальных дизайнах при связи показывается свой текст канала,
/// а `status.text` используется только когда связи нет. Цвета —
/// параметрами: «Эфир» берёт тёмные оттенки на светлой теме, остальные —
/// голые Colors.red/orange/green. «Классика» дополнительно передаёт
/// [connectedBusyText]/[connectedBusyColor]: при занятом канале
/// у неё «Канал занят» вместо «Подключено к УПТС-РК1».
({String text, Color color}) connectionStatusLabel(
  ChatControllerContract controller, {
  required Color disconnected,
  required Color connecting,
  required Color connected,
  required Color error,
  String? connectedBusyText,
  Color? connectedBusyColor,
}) {
  switch (controller.connectionStatus) {
    case ConnectionStatus.disconnected:
      return (
        text: controller.networkHint.isNotEmpty
            ? controller.networkHint
            : AppLocale.strings.noConnection,
        color: disconnected,
      );
    case ConnectionStatus.connecting:
      return (text: AppLocale.strings.connecting, color: connecting);
    case ConnectionStatus.connected:
      if (controller.channelBusy && connectedBusyText != null) {
        return (
          text: connectedBusyText,
          color: connectedBusyColor ?? connected,
        );
      }
      return (text: AppLocale.strings.connected, color: connected);
    case ConnectionStatus.error:
      return (text: controller.connectionError, color: error);
  }
}

/// Кнопка «Подключить» при отсутствии связи: спиннер, пока
/// `controller.isBusy` — то есть и при подключении, и при отключении
/// (`ChatControllerContract.isBusy => _connection.isBusy ||
/// _isConnectAttemptRunning`, где `_connection.isBusy =>
/// _isConnecting || _isDisconnecting`). Флаг `_isConnectAttemptRunning`
/// ставится и на время привязки к Wi-Fi и ping'а платы до вызова
/// `_connection.connect()` — спиннер показывается и в этой фазе.
/// Цвет — параметром, рамка — флагом [side].
class ReconnectButton extends StatelessWidget {
  const ReconnectButton({
    super.key,
    required this.controller,
    required this.color,
    this.side = true,
    this.padding,
    this.minimumSize,
  });

  final ChatControllerContract controller;
  final Color color;
  final bool side;
  final EdgeInsetsGeometry? padding;
  final Size? minimumSize;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: color,
        side: side ? BorderSide(color: color) : null,
        padding: padding,
        minimumSize: minimumSize,
      ),
      onPressed:
          controller.isBusy ? null : () => controller.reconnect(),
      child: controller.isBusy
          ? SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: color,
              ),
            )
          : Text(context.l10n.connect),
    );
  }
}

class NotificationsDeniedWarning extends StatelessWidget {
  const NotificationsDeniedWarning({
    super.key,
    required this.color,
  });

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      context.l10n.notificationsDenied,
      style: TextStyle(
        fontSize: 11,
        color: color,
      ),
    );
  }
}

/// Полоса канала: обязательно — точка и текст канала/статуса;
/// условно — имя (только `isConnected && showMyName`), WiFi
/// (только при `wifiText != null` — проверяется null, а не пустота:
/// пустая строка тоже отрисовалась бы), предупреждение про уведомления
/// (только при `notificationsDenied`), кнопка «Подключить»
/// (только при `error`/`disconnected`).
///
/// Это обобщение полосы «Эфира»: «Рация» и «Минимал» пользуются
/// той же разметкой со своими цветами, текстами и отступами.
/// «Классика» полосу не использует — у неё свой блок статуса
/// (иконка, IP и имя отдельными строками), но она берёт отсюда
/// [ReconnectButton], [NotificationsDeniedWarning]
/// и [connectionStatusLabel].
class ChannelStrip extends StatelessWidget {
  const ChannelStrip({
    super.key,
    required this.controller,
    required this.channelText,
    required this.channelTextStyle,
    required this.dotColor,
    required this.reconnectColor,
    required this.warningColor,
    this.backgroundColor,
    this.decoration,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    this.dotSize = 8,
    this.dotGlow = true,
    this.wifiText,
    this.wifiStyle,
    this.showMyName = false,
    this.myNameStyle,
    this.reconnectSide = true,
    this.reconnectMinimumSize = const Size(0, 48),
    this.warningPadding = EdgeInsets.zero,
  });

  final ChatControllerContract controller;
  final String channelText;
  final TextStyle channelTextStyle;
  final Color dotColor;
  final Color reconnectColor;
  final Color warningColor;
  final Color? backgroundColor;
  final BoxDecoration? decoration;
  final EdgeInsetsGeometry padding;
  final double dotSize;
  final bool dotGlow;
  final String? wifiText;
  final TextStyle? wifiStyle;
  final bool showMyName;
  final TextStyle? myNameStyle;
  final bool reconnectSide;
  final Size reconnectMinimumSize;
  final EdgeInsetsGeometry warningPadding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: decoration,
      color: decoration == null ? backgroundColor : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusDot(
                color: dotColor,
                size: dotSize,
                glow: dotGlow,
                glowBlur: 5,
                glowAlpha: 0.6,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  channelText,
                  style: channelTextStyle,
                ),
              ),
              if (controller.isConnected && showMyName)
                Text(
                  controller.myName,
                  style: myNameStyle,
                ),
              if (controller.connectionStatus == ConnectionStatus.error ||
                  controller.connectionStatus ==
                      ConnectionStatus.disconnected)
                ReconnectButton(
                  controller: controller,
                  color: reconnectColor,
                  side: reconnectSide,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  minimumSize: reconnectMinimumSize,
                ),
            ],
          ),
          if (wifiText != null) ...[
            const SizedBox(height: 4),
            Text(
              wifiText!,
              style: wifiStyle,
            ),
          ],
          if (controller.notificationsDenied)
            Padding(
              padding: warningPadding,
              child: NotificationsDeniedWarning(color: warningColor),
            ),
        ],
      ),
    );
  }
}

// ============================
// Поле ввода
// ============================

/// Поле ввода и кнопка отправки.
///
/// Общее у всех дизайнов: контроллер, фокус, одна строка
/// (переводы строк запрещены), maxLength + жёсткий лимит,
/// счётчик, send-экшн, очистка composing.
/// Своё у каждого дизайна: оформление поля ([decoration] — рамка,
/// подсказка, суффикс-счётчик), стиль текста и кнопка отправки
/// ([sendButton]; у «Классики» её нет — отправка suffixIcon
/// внутри decoration). Счётчик по умолчанию скрыт
/// (SizedBox.shrink), «Классика» передаёт свой [counterBuilder].
class MessageComposer extends StatelessWidget {
  const MessageComposer({
    super.key,
    required this.textController,
    required this.focusNode,
    required this.enabled,
    required this.maxLength,
    required this.decoration,
    required this.onSend,
    this.sendButton,
    this.textStyle,
    this.padding = const EdgeInsets.all(12.0),
    this.gapWidth = 10,
    this.counterBuilder,
  });

  final TextEditingController textController;
  final FocusNode focusNode;
  final bool enabled;
  final int maxLength;
  final InputDecoration decoration;
  final VoidCallback onSend;
  final Widget? sendButton;
  final TextStyle? textStyle;
  final EdgeInsetsGeometry padding;
  final double gapWidth;
  final InputCounterWidgetBuilder? counterBuilder;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: TextField(
              controller: textController,
              focusNode: focusNode,
              enabled: enabled,
              minLines: 1,
              maxLines: 4,
              // Сообщение — одна строка: переводы строк запрещены,
              // длинные тексты переносятся визуально.
              inputFormatters: [
                FilteringTextInputFormatter.deny(RegExp(r'[\r\n]')),
              ],
              maxLength: maxLength,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              buildCounter: counterBuilder ??
                  (
                    context, {
                    required currentLength,
                    required isFocused,
                    maxLength,
                  }) {
                    return const SizedBox.shrink();
                  },
              textInputAction: TextInputAction.send,
              keyboardType: TextInputType.text,
              style: textStyle,
              decoration: decoration,
              // A chat send is not the end of editing. The default
              // send action unfocuses the field before onSubmitted.
              onEditingComplete: textController.clearComposing,
              onSubmitted: (_) => onSend(),
            ),
          ),
          if (sendButton != null) ...[
            SizedBox(width: gapWidth),
            sendButton!,
          ],
        ],
      ),
    );
  }
}

// ============================
// Сообщения: статусы, дни, система, пусто, список
// ============================

/// Иконка статуса доставки своего сообщения.
/// [deliveredIcon]: «Эфир» и «Классика» — done, «Минимал» — done_all.
/// «Рация» иконку не использует: статусы — текстовыми знаками
/// в строке лога (для неудачной отправки — « ✕» красным, а не галочка).
class StatusIcon extends StatelessWidget {
  const StatusIcon({
    super.key,
    required this.message,
    required this.color,
    this.deliveredIcon = Icons.done,
    this.errorColor,
  });

  final Message message;
  final Color color;
  final IconData deliveredIcon;
  final Color? errorColor;

  @override
  Widget build(BuildContext context) {
    switch (message.status) {
      case MessageStatus.sending:
        return Icon(
          Icons.schedule,
          size: 12,
          color: color,
        );
      case MessageStatus.delivered:
        return Icon(
          deliveredIcon,
          size: 12,
          color: color,
        );
      case MessageStatus.failed:
        return Tooltip(
          message: context.l10n.deviceNotConfirmed,
          child: Icon(
            Icons.error_outline,
            size: 12,
            color: errorColor ?? color,
          ),
        );
    }
  }
}

/// Разделитель дней: центрированная подпись, опционально плашкой
/// ([decoration] + [innerPadding] — «Эфир») или капсом ([uppercase] —
/// «Рация»). Внешний отступ — [padding]: «Эфир» 6/4, остальные
/// (кроме «Классики», которая `DayDivider` не использует) — 8/6.
class DayDivider extends StatelessWidget {
  const DayDivider({
    super.key,
    required this.text,
    required this.style,
    this.padding,
    this.decoration,
    this.innerPadding,
    this.uppercase = false,
  });

  final String text;
  final TextStyle style;
  final EdgeInsetsGeometry? padding;
  final BoxDecoration? decoration;
  final EdgeInsetsGeometry? innerPadding;
  final bool uppercase;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding ?? EdgeInsets.zero,
      child: Center(
        child: Container(
          padding: innerPadding,
          decoration: decoration,
          child: Text(
            uppercase ? text.toUpperCase() : text,
            textAlign: TextAlign.center,
            style: style,
          ),
        ),
      ),
    );
  }
}

/// Служебное уведомление платы: центрированная строка, опционально
/// плашкой ([decoration] + [innerPadding] — «Эфир»).
/// [text] — исходный текст платы; известные шаблоны переводятся на язык
/// интерфейса при рендере ([localizedSystemText]). [decorated] — обёртка
/// «— текст —» («Рация»).
class SystemLine extends StatelessWidget {
  const SystemLine({
    super.key,
    required this.text,
    required this.style,
    this.padding,
    this.decoration,
    this.innerPadding,
    this.decorated = false,
  });

  final String text;
  final TextStyle style;
  final EdgeInsetsGeometry? padding;
  final BoxDecoration? decoration;
  final EdgeInsetsGeometry? innerPadding;
  final bool decorated;

  @override
  Widget build(BuildContext context) {
    final shown = localizedSystemText(text, context.l10n);
    return Padding(
      padding: padding ?? EdgeInsets.zero,
      child: Center(
        child: Container(
          padding: innerPadding,
          decoration: decoration,
          child: Text(
            decorated ? '— $shown —' : shown,
            textAlign: TextAlign.center,
            style: style,
          ),
        ),
      ),
    );
  }
}

/// Пустое состояние списка: иконка, заголовок, опционально подзаголовок.
/// «Классика» обе строки передаёт одним [title] с «\n», «Минимал» —
/// только [title]; заголовок и подзаголовок раздельно —
/// у остальных дизайнов.
class EmptyChatState extends StatelessWidget {
  const EmptyChatState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.iconColor,
    required this.titleStyle,
    this.subtitleStyle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color iconColor;
  final TextStyle titleStyle;
  final TextStyle? subtitleStyle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 64,
            color: iconColor,
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: titleStyle,
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: subtitleStyle,
            ),
          ],
        ],
      ),
    );
  }
}

/// Перевёрнутый список сообщений с пустым состоянием.
/// Вычисляет смену дня ([dayChanged] через [isSameDay]) и отдаёт
/// отрисовку строки в [itemBuilder]: (сообщение, предыдущее,
/// сменился ли день). «Эфир» список не использует: там свой
/// _MessageList с группировкой и анимацией появления.
class ChatMessageList extends StatelessWidget {
  const ChatMessageList({
    super.key,
    required this.messages,
    required this.scrollController,
    required this.emptyState,
    required this.itemBuilder,
  });

  final List<Message> messages;
  final ScrollController scrollController;
  final Widget emptyState;
  final Widget Function(
    BuildContext context,
    Message message,
    Message? previous,
    bool dayChanged,
  ) itemBuilder;

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) return emptyState;
    return ListView.builder(
      controller: scrollController,
      reverse: true,
      itemCount: messages.length,
      itemBuilder: (context, index) {
        // Список перевёрнут: index 0 — последнее сообщение.
        final i = messages.length - 1 - index;
        final msg = messages[i];
        final prev = i > 0 ? messages[i - 1] : null;
        final dayChanged =
            prev == null || !isSameDay(prev.timestamp, msg.timestamp);
        return itemBuilder(context, msg, prev, dayChanged);
      },
    );
  }
}
