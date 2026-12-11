import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import 'chat_controller.dart';
import 'chat_controller_contract.dart';
import 'chat_protocol.dart';
import 'update_service.dart';

/// Насколько далеко от низа (в px) пользователь ещё считается «у низа»:
/// список перевёрнут, 0 — самое новое сообщение.
const _scrollBottomThreshold = 100.0;

/// Что сделать по системному «Назад»: остаться, свернуть или выйти.
enum _BackAction { cancel, minimize, exit }

String formatTime(DateTime time) {
  final h = time.hour.toString().padLeft(2, '0');
  final m = time.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Подпись разделителя дней: «Сегодня», «Вчера» или дата.
String formatDay(DateTime day) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final that = DateTime(day.year, day.month, day.day);
  final diff = today.difference(that).inDays;
  if (diff == 0) return 'Сегодня';
  if (diff == 1) return 'Вчера';
  return '${day.day.toString().padLeft(2, '0')}.'
      '${day.month.toString().padLeft(2, '0')}.${day.year}';
}

/// Общая логика экранов чата («Эфир», «Классика», «Рация», «Минимал»):
/// жизненный цикл, подписка на контроллер, отправка, диалоги имени и выхода.
/// Экраны отвечают только за отрисовку, поэтому правка здесь действует на
/// все дизайны сразу.
///
/// Экран должен подмешать [WidgetsBindingObserver] сам: зарегистрировать
/// себя в `initState`, снять в `dispose` и передать
/// `didChangeAppLifecycleState` в [handleLifecycle].
mixin ChatScreenBase<T extends StatefulWidget> on State<T> {
  /// Общий контроллер и черновик из `ChatHome`: переживают смену дизайна.
  /// Если заданы, экран их не инициализирует и не уничтожает.
  ChatControllerContract? get sharedController;
  TextEditingController? get sharedDraft;

  /// Фабрика контроллера для тестов, когда общий не передан.
  ChatControllerContract Function()? get controllerFactory;
  bool get isLinux;

  late final ChatControllerContract controller;
  late final TextEditingController textController;
  final TextEditingController nameController = TextEditingController();
  final ScrollController scrollController = ScrollController();
  final FocusNode inputFocusNode = FocusNode();
  late AppLifecycleState _appLifecycleState;
  bool _restoreKeyboardOnResume = false;

  /// Вызывать из `initState` после `super.initState()`.
  void initChat() {
    _appLifecycleState =
        WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed;

    textController = sharedDraft ?? TextEditingController();
    final shared = sharedController;
    controller = (shared ?? controllerFactory?.call() ?? ChatController())
      ..onMessageAdded = scrollToBottom
      ..onSnackBar = showSnack
      ..addListener(onControllerChanged);

    if (shared == null) {
      controller.init();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        UpdateService().checkForUpdate();
      });
    }
  }

  /// Вызывать из `dispose` до `super.dispose()`.
  void disposeChat() {
    // При смене дизайна новый экран подписывается раньше, чем уничтожается
    // старый: чужие колбэки не трогаем.
    if (controller.onMessageAdded == scrollToBottom) {
      controller.onMessageAdded = null;
    }
    if (controller.onSnackBar == showSnack) {
      controller.onSnackBar = null;
    }
    controller.removeListener(onControllerChanged);
    if (sharedController == null) controller.dispose();
    if (sharedDraft == null) textController.dispose();
    nameController.dispose();
    inputFocusNode.dispose();
    scrollController.dispose();
  }

  /// Вызывать из `didChangeAppLifecycleState` после `super`.
  void handleLifecycle(AppLifecycleState state) {
    debugPrint('App lifecycle: $state');
    if (_appLifecycleState == AppLifecycleState.resumed &&
        state != AppLifecycleState.resumed) {
      _restoreKeyboardOnResume = !isLinux &&
          Theme.of(context).platform == TargetPlatform.android &&
          inputFocusNode.hasFocus &&
          View.of(context).viewInsets.bottom > 0;
    }
    _appLifecycleState = state;
    controller.setForeground(state == AppLifecycleState.resumed);

    if (state == AppLifecycleState.resumed && _restoreKeyboardOnResume) {
      _restoreKeyboardOnResume = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            _appLifecycleState != AppLifecycleState.resumed ||
            !controller.isConnected ||
            !inputFocusNode.hasFocus ||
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

  void onControllerChanged() {
    if (mounted) setState(() {});
  }

  void showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!scrollController.hasClients) return;
      // Не вырываем пользователя из истории: скроллим вниз, только если
      // он уже у низа (или рядом).
      if (scrollController.position.pixels > _scrollBottomThreshold) return;
      scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  // ============================
  // Actions
  // ============================

  Future<void> send() async {
    if (!controller.isConnected) return;

    // Keep typing after a send-button tap. Do this before awaiting so a late
    // completion cannot take focus from another field or a disposed screen.
    inputFocusNode.requestFocus();
    final draft = textController.text;
    final text = draft.trim();
    if (text.isEmpty) return;

    // Канал занят: плата ставит сообщение в TX-очередь и ждёт
    // освобождения канала до BCL_TIMEOUT_MS=30000; мгновенно
    // отклоняет отправку guard в приложении.
    // Команды BCL — исключение: плата перехватывает их до ожидания BCL.
    // BCL-команда — единственный способ снять блокировку мгновенно
    // действием пользователя; флаг также снимается сам — таймером
    // _channelBusyHold 10 с и при разрыве соединения.
    if (controller.channelBusy && !isBclCommand(text)) {
      showSnack('Канал занят, подождите');
      return;
    }

    final sent = await controller.sendMessage(text);
    if (!mounted) return;
    if (sent && textController.text == draft) textController.clear();
  }

  Future<void> showChangeNameDialog() async {
    nameController.text = controller.myName;

    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Изменить имя'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                maxLength: controller.maxNameLength,
                decoration: const InputDecoration(
                  labelText: 'Ваше имя в чате',
                  border: OutlineInputBorder(),
                  hintText: 'Введите новое имя',
                ),
                autofocus: true,
              ),
              const SizedBox(height: 10),
              Text(
                'Текущее имя: ${controller.myName}',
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
                final newName = nameController.text.trim();
                final error = await controller.setName(newName);
                if (error != null) {
                  showSnack(error);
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
  Future<void> onBackPressed() async {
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
        await controller.moveToBackground();
        break;
      case _BackAction.exit:
        await exitApp();
        break;
      case _BackAction.cancel:
      case null:
        break;
    }
  }

  Future<void> confirmExit() async {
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
    await exitApp();
  }

  Future<void> exitApp() async {
    final closedByPlatform = await controller.exit();
    if (closedByPlatform) return;

    if (Platform.isAndroid) {
      await SystemNavigator.pop();
    } else {
      debugPrint('App exit: closing desktop window');
      await windowManager.close();
    }
  }
}
