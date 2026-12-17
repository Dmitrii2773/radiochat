import 'dart:convert';

import 'l10n/l10n.dart';

/// Разбор и сборка кадров WebSocket-протокола ESP32.
///
/// Логика вынесена отдельно, потому что это одна из тестируемых без UI
/// частей клиента (protocol / store / connection).
enum IncomingKind {
  /// Пустой или неразбираемый кадр — игнорируем.
  ignore,

  /// Проверка живости от прошивки, ждёт "pong".
  ping,

  /// Служебное уведомление "System:<текст>".
  system,

  /// Обычное сообщение "<имя>:<id>:<текст>".
  chat,
}

class IncomingFrame {
  final IncomingKind kind;

  /// Имя отправителя для [IncomingKind.chat].
  final String from;

  /// Уникальный идентификатор сообщения. Присутствует в новом протоколе;
  /// для кадров без id (legacy / System) — пустая строка.
  final String id;

  /// Текст для [IncomingKind.chat] и [IncomingKind.system].
  final String text;

  /// Ключ для сверки с собственными отправленными кадрами. В новом протоколе
  /// это ровно id; в legacy-формате — нормализованный вид "<имя>:<текст>".
  final String echoKey;

  /// Кадр из буфера прошивки ("hist:<имя>:<id>:<текст>"), досланный после
  /// переподключения. Показывается в чате, но без звука и уведомления.
  final bool isHistory;

  /// Служебное уведомление "Канал занят, сообщение не отправлено":
  /// плата отклонила отправку после ожидания BCL (см. main.c).
  final bool isChannelBusy;

  /// Служебное уведомление "Очередь передачи занята, сообщение не
  /// отправлено": очередь TX на плате переполнена, кадр отклонён сразу.
  final bool isTxQueueFull;

  /// Служебное уведомление о выключенном BCL: статус «BCL выключен» или
  /// broadcast «BCL выключен оператором X». Префикс, а не точное
  /// совпадение: у тоггла есть суффикс с именем оператора.
  final bool isBclDisabled;

  const IncomingFrame._(
    this.kind, {
    this.from = '',
    this.id = '',
    this.text = '',
    this.echoKey = '',
    this.isHistory = false,
    this.isChannelBusy = false,
    this.isTxQueueFull = false,
    this.isBclDisabled = false,
  });

  static const IncomingFrame ignored = IncomingFrame._(IncomingKind.ignore);
  static const IncomingFrame ping = IncomingFrame._(IncomingKind.ping);
}

/// Максимальная длина WS-кадра, которую принимает прошивка
/// (WS_MAX_FRAME_LEN в wifi_common.h). Считается в байтах UTF-8,
/// а не в символах: кириллица занимает по два байта.
const int kMaxFrameBytes = 1024;

/// Текстовые команды управления BCL (Busy Channel Lockout) на плате.
/// Отправляются как обычные сообщения; плата перехватывает их до постановки
/// в очередь: в эфир и в историю они не попадают, а ответ приходит
/// служебным уведомлением `System:`. Сравнение на плате — точное совпадение
/// строки, не префикс: `/*bcl?*/` не срабатывает как тоггл.
const String kBclToggleCommand = '/*bcl*/';
const String kBclStatusCommand = '/*bcl?*/';

/// Точное совпадение без обрезки пробелов — в отличие от проверки
/// платы, где сначала `bcl_trim`; живого эффекта нет — оба вызова
/// сначала делают `trim()`.
bool isBclCommand(String text) =>
    text == kBclToggleCommand || text == kBclStatusCommand;

/// Префикс, которым прошивка помечает досланные из буфера сообщения
/// (history_send_to в wifi_history.c).
const String kHistoryPrefix = 'hist:';

/// Текст уведомления платы об отклонении отправки после ожидания BCL
/// (wifi_link_notify_all("Канал занят, сообщение не отправлено") в
/// esp/main/main.c). Сравнивается точно, а не через contains('занят'):
/// подстрока ловила бы и другие уведомления.
const String kChannelBusySystemText = 'Канал занят, сообщение не отправлено';

/// Текст уведомления платы о переполнении очереди передачи
/// (ws_notify в esp/main/wifi_ws.c): кадр отклонён сразу, до попытки
/// передачи. Отклонённое сообщение — последнее отправленное.
const String kTxQueueFullSystemText =
    'Очередь передачи занята, сообщение не отправлено';

/// Префикс уведомлений платы о выключенном BCL: ответ на `/*bcl?*/`
/// («BCL выключен») и broadcast тоггла («BCL выключен оператором X»,
/// bcl_apply_command в main/wifi_ws.c). Если BCL выключен, новых
/// уведомлений о занятом канале не будет — флаг занятости можно снять.
const String kBclDisabledSystemPrefix = 'BCL выключен';

/// Префикс уведомлений платы о включённом BCL — пара к
/// [kBclDisabledSystemPrefix] («BCL включен», «BCL включен оператором X»).
const String kBclEnabledSystemPrefix = 'BCL включен';

/// Текст уведомления платы о слишком частой отправке (ws_notify в
/// esp/main/wifi_ws.c): кадр отклонён троттлингом.
const String kTooFastSystemText = 'Слишком быстро';

/// Суффикс broadcast-уведомления о переключении BCL с именем оператора:
/// «BCL включен оператором X» (snprintf в bcl_apply_command).
const String _kBclByOperatorInfix = ' оператором ';

/// Остальные служебные уведомления платы (ws_notify в esp/main/wifi_ws.c),
/// сравниваются точно.
const String kInvalidNameSystemText = 'Недопустимое имя';
const String kMessageTooLongToTransmitSystemText =
    'Сообщение слишком длинное для передачи';
const String kMessageTooLongSystemText = 'Сообщение слишком длинное';
const String kTransmitterUnavailableSystemText = 'Передатчик недоступен';
const String kOutOfMemorySystemText = 'Недостаточно памяти';

/// Уведомление о неполном приёме из эфира с числами блоков
/// (snprintf в esp/main/main.c).
final RegExp _kReceivedIncompletePattern = RegExp(
    r'^Сообщение из эфира принято не полностью \(получено блоков: (\d+) из (\d+)\)$');

/// Перевод служебного уведомления платы для показа в чате.
///
/// Прошивка шлёт System-тексты по-русски; известные шаблоны показываем на
/// языке интерфейса, неизвестные — как есть. Перевод только при рендере:
/// в истории хранится исходный текст, поэтому смена языка приложения
/// переводит и старые уведомления. Сопоставление для логики (полоса
/// канала, снятие флага занятости) идёт по исходному тексту в
/// [parseIncomingFrame] и от перевода не зависит.
String localizedSystemText(String raw, AppLocalizations l10n) {
  switch (raw) {
    case kChannelBusySystemText:
      return l10n.systemChannelBusy;
    case kTxQueueFullSystemText:
      return l10n.systemTxQueueBusy;
    case kTooFastSystemText:
      return l10n.systemTooFast;
    case kBclEnabledSystemPrefix:
      return l10n.systemBclOn;
    case kBclDisabledSystemPrefix:
      return l10n.systemBclOff;
    case kInvalidNameSystemText:
      return l10n.systemInvalidName;
    case kMessageTooLongToTransmitSystemText:
      return l10n.systemMessageTooLongToTransmit;
    case kMessageTooLongSystemText:
      return l10n.systemMessageTooLong;
    case kTransmitterUnavailableSystemText:
      return l10n.systemTransmitterUnavailable;
    case kOutOfMemorySystemText:
      return l10n.systemOutOfMemory;
  }
  final incomplete = _kReceivedIncompletePattern.firstMatch(raw);
  if (incomplete != null) {
    return l10n.systemReceivedIncomplete(
      int.parse(incomplete.group(1)!),
      int.parse(incomplete.group(2)!),
    );
  }
  for (final (prefix, byOperator) in [
    (kBclEnabledSystemPrefix, l10n.systemBclOnBy),
    (kBclDisabledSystemPrefix, l10n.systemBclOffBy),
  ]) {
    final head = '$prefix$_kBclByOperatorInfix';
    if (raw.startsWith(head) && raw.length > head.length) {
      return byOperator(raw.substring(head.length));
    }
  }
  return raw;
}

int _idCounter = 0;

/// Все id — прошивки (`p<hex>`, `r<hex>`) и клиента ([generateMessageId]) —
/// состоят только из латинских букв и цифр. Всё остальное между первым и
/// вторым ':' считается началом legacy-текста.
final RegExp _idPattern = RegExp(r'^[A-Za-z0-9]{1,32}$');

bool looksLikeMessageId(String s) => _idPattern.hasMatch(s);

/// Генерирует короткий уникальный идентификатор кадра.
///
/// Включает временную метку и монотонный счётчик, не содержит ':'.
String generateMessageId() {
  final time = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  _idCounter = (_idCounter + 1) & 0xffffff;
  return '$time${_idCounter.toRadixString(36)}';
}

/// Кадр отправки сообщения в эфир.
///
/// Новый формат: `msg:<имя>:<id>:<текст>`. [id] нужен для однозначного
/// распознавания эха, особенно когда подряд идут два одинаковых текста.
String buildMessageFrame(String name, String text, {String? id}) {
  final effectiveId = id ?? '';
  return effectiveId.isEmpty
      ? 'msg:$name:$text'
      : 'msg:$name:$effectiveId:$text';
}

/// Кадр регистрации имени.
String buildSetNameFrame(String name) => 'setName:$name';

/// Предел имени в прошивке (WS_NAME_MAX в wifi_common.h, включая '\0'),
/// в байтах UTF-8: более длинное имя плата молча обрежет.
/// UI ограничивает имя сильнее — maxNameLength = 7 символов.
const int kMaxNameBytes = 31;

/// Служебные префиксы кадров платы: такие имена запрещены
/// в name_is_valid() прошивки, иначе их можно было бы подделать.
const Set<String> kReservedNames = {'hist', 'ping', 'pong'};

/// Те же правила, что name_is_valid() в прошивке, плюс ограничение длины
/// (его в прошивке нет: name_is_valid() длину не проверяет, длинное имя
/// прошивка молча обрезает через strlcpy).
/// Возвращает текст ошибки или null.
String? validateName(String name) {
  if (name.isEmpty) return AppLocale.strings.nameEmpty;
  if (name.contains(':')) return AppLocale.strings.nameColon;
  if (name.startsWith('System')) return AppLocale.strings.nameStartsSystem;
  if (kReservedNames.contains(name)) {
    return AppLocale.strings.nameReserved(name);
  }
  if (utf8.encode(name).length > kMaxNameBytes) {
    return AppLocale.strings.nameTooLongBytes(kMaxNameBytes);
  }
  return null;
}

/// Ключ, по которому входящий кадр сверяется с очередью исходящих.
///
/// Если [id] задан — используется он, иначе возвращается fallback
/// "<имя>:<текст>" для совместимости со старыми кадрами без id.
String echoKeyFor(String name, String text, {String? id}) {
  if (id != null && id.isNotEmpty) return id;
  return '$name:$text';
}

/// Прошивка ограничивает именно длину кадра в байтах.
int frameByteLength(String frame) => utf8.encode(frame).length;

bool messageFitsFrame(String name, String text, {String? id}) =>
    frameByteLength(buildMessageFrame(name, text, id: id)) <= kMaxFrameBytes;

/// Разбирает входящий кадр. Пробелы по краям обрезаются так же, как это
/// делал ChatScreen, поэтому echoKey совпадает с отправленным кадром.
IncomingFrame parseIncomingFrame(String raw) {
  var message = raw.trim();
  if (message.isEmpty) return IncomingFrame.ignored;

  var isHistory = false;
  if (message.startsWith(kHistoryPrefix)) {
    isHistory = true;
    message = message.substring(kHistoryPrefix.length).trim();
    if (message.isEmpty) return IncomingFrame.ignored;
  }

  if (message == 'ping') return IncomingFrame.ping;

  if (message.startsWith('System:')) {
    final text = message.substring(7).trim();
    return IncomingFrame._(
      IncomingKind.system,
      text: text,
      isChannelBusy: text == kChannelBusySystemText,
      isTxQueueFull: text == kTxQueueFullSystemText,
      isBclDisabled: text.startsWith(kBclDisabledSystemPrefix),
    );
  }

  // Ожидаемый формат: <имя>:<id>:<текст> (новый) или <имя>:<текст> (legacy)
  final firstSeparator = message.indexOf(':');
  if (firstSeparator <= 0) return IncomingFrame.ignored;

  final from = message.substring(0, firstSeparator);
  final afterFrom = message.substring(firstSeparator + 1);

  final secondSeparator = afterFrom.indexOf(':');
  final id = secondSeparator > 0 ? afterFrom.substring(0, secondSeparator) : '';
  if (id.isNotEmpty && looksLikeMessageId(id)) {
    final text = afterFrom.substring(secondSeparator + 1).trim();
    if (text.isEmpty) return IncomingFrame.ignored;
    return IncomingFrame._(
      IncomingKind.chat,
      from: from,
      id: id,
      text: text,
      echoKey: echoKeyFor(from, text, id: id),
      isHistory: isHistory,
    );
  } else {
    final text = afterFrom.trim();
    if (text.isEmpty) return IncomingFrame.ignored;
    return IncomingFrame._(
      IncomingKind.chat,
      from: from,
      text: text,
      echoKey: echoKeyFor(from, text),
      isHistory: isHistory,
    );
  }
}
