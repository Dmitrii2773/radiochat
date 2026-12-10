import 'package:flutter_test/flutter_test.dart';
import 'package:radiochat/app_design.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() {
    AppDesign.current.value = AppDesign.defaultDesign;
  });

  test('fromName: неизвестное имя — дизайн по умолчанию «Классика»', () {
    expect(AppDesign.fromName(null), AppDesign.classic);
    expect(AppDesign.fromName('bogus'), AppDesign.classic);
    expect(AppDesign.fromName('efir'), AppDesign.efir);
  });

  test('fromName: все дизайны находятся по имени', () {
    expect(AppDesign.fromName('classic'), AppDesign.classic);
    expect(AppDesign.fromName('racia'), AppDesign.racia);
    expect(AppDesign.fromName('minimal'), AppDesign.minimal);
  });

  test('порядок в переключателе: Классика / Рация / Эфир / Минимал', () {
    expect(
      AppDesign.values.map((d) => d.label).toList(),
      ['Классика', 'Рация', 'Эфир', 'Минимал'],
    );
  });

  test('select сохраняет дизайн и перечитывается через load', () async {
    SharedPreferences.setMockInitialValues({});
    await AppDesign.select(AppDesign.racia);
    expect(AppDesign.current.value, AppDesign.racia);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_design'), 'racia');
    AppDesign.current.value = AppDesign.defaultDesign;
    await AppDesign.load();
    expect(AppDesign.current.value, AppDesign.racia);
  });
}

