import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n/l10n.dart';

/// Дизайны чата, из которых пользователь выбирает внешний вид
/// приложения: «Классика» — исходный экран из main, «Рация» — аппаратный
/// стиль из design-racia, «Эфир» — redesign с полосой канала и
/// группировкой, «Минимал» — plain-строки без пузырей.
/// Порядок в списке — именно такой: похожие «Классика» и «Эфир»
/// разведены «Рацией», чтобы соседние варианты выглядели по-разному.
enum AppDesign {
  classic('Классика'),
  racia('Рация'),
  efir('Эфир'),
  minimal('Минимал');

  const AppDesign(this.label);

  final String label;

  String localizedLabel(AppLocalizations l10n) {
    switch (this) {
      case AppDesign.classic:
        return l10n.designClassic;
      case AppDesign.racia:
        return l10n.designRacia;
      case AppDesign.efir:
        return l10n.designEfir;
      case AppDesign.minimal:
        return l10n.designMinimal;
    }
  }

  static const AppDesign defaultDesign = AppDesign.classic;
  static const _prefKey = 'app_design';

  /// Текущий дизайн; MaterialApp перестраивается при изменении.
  static final ValueNotifier<AppDesign> current =
      ValueNotifier(defaultDesign);

  static AppDesign fromName(String? name) => AppDesign.values.firstWhere(
        (d) => d.name == name,
        orElse: () => defaultDesign,
      );

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    current.value = fromName(prefs.getString(_prefKey));
  }

  static Future<void> select(AppDesign design) async {
    current.value = design;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, design.name);
  }
}

/// Диалог выбора дизайна: список, текущий отмечен галочкой.
Future<void> showDesignDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: Text(context.l10n.design),
        content: ValueListenableBuilder<AppDesign>(
          valueListenable: AppDesign.current,
          builder: (context, selected, _) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final d in AppDesign.values)
                  ListTile(
                    key: ValueKey(d),
                    title: Text(d.localizedLabel(context.l10n)),
                    trailing:
                        selected == d ? const Icon(Icons.check) : null,
                    onTap: () => AppDesign.select(d),
                  ),
              ],
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.close),
          ),
        ],
      );
    },
  );
}
