import 'package:flutter/material.dart';

import 'app_design.dart';
import 'chat_controller.dart';
import 'chat_controller_contract.dart';
import 'screen_classic.dart';
import 'screen_minimal.dart';
import 'screen_pro.dart';
import 'screen_racia.dart';
import 'update_service.dart';

/// Владеет контроллером чата и черновиком, а экран выбранного дизайна
/// только отображает их: смена дизайна не рвёт соединение и не очищает
/// ленту.
class ChatHome extends StatefulWidget {
  const ChatHome({
    super.key,
    required this.design,
    required this.isLinux,
    this.controllerFactory,
  });

  final AppDesign design;
  final bool isLinux;
  final ChatControllerContract Function()? controllerFactory;

  @override
  State<ChatHome> createState() => _ChatHomeState();
}

class _ChatHomeState extends State<ChatHome> {
  late final ChatControllerContract _controller;
  final TextEditingController _draft = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller = (widget.controllerFactory?.call() ?? ChatController())
      ..init();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      UpdateService().checkForUpdate();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    switch (widget.design) {
      case AppDesign.classic:
        return ClassicScreen(
          isLinux: widget.isLinux,
          sharedController: _controller,
          sharedDraft: _draft,
        );
      case AppDesign.racia:
        return RaciaScreen(
          isLinux: widget.isLinux,
          sharedController: _controller,
          sharedDraft: _draft,
        );
      case AppDesign.efir:
        return ChatScreen(
          isLinux: widget.isLinux,
          sharedController: _controller,
          sharedDraft: _draft,
        );
      case AppDesign.minimal:
        return MinimalScreen(
          isLinux: widget.isLinux,
          sharedController: _controller,
          sharedDraft: _draft,
        );
    }
  }
}
