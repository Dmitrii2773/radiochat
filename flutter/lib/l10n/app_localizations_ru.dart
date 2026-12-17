import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'Радиочат';

  @override
  String get deviceName => 'УПТС⁠-⁠РК1';

  @override
  String get appColor => 'Цвет приложения';

  @override
  String get design => 'Дизайн';

  @override
  String get changeName => 'Изменить имя';

  @override
  String get aboutApp => 'О приложении';

  @override
  String get exit => 'Выйти';

  @override
  String get close => 'Закрыть';

  @override
  String get languageAuto => 'Авто (язык телефона)';

  @override
  String get cancel => 'Отмена';

  @override
  String get save => 'Сохранить';

  @override
  String get minimize => 'Свернуть';

  @override
  String get menu => 'Меню';

  @override
  String get soundOff => 'Выключить звук';

  @override
  String get soundOn => 'Включить звук';

  @override
  String get connect => 'Подключить';

  @override
  String get noConnection => 'Нет подключения';

  @override
  String get connecting => 'Подключение к УПТС⁠-⁠РК1...';

  @override
  String get connected => 'Подключено к УПТС⁠-⁠РК1';

  @override
  String get channelBusy => 'Канал занят';

  @override
  String get channelBusyWait => 'Канал занят, подождите';

  @override
  String get channelFree => 'Канал свободен';

  @override
  String get channelBusyCaps => 'КАНАЛ ЗАНЯТ';

  @override
  String get channelFreeCaps => 'КАНАЛ СВОБОДЕН';

  @override
  String get channelNotBusyCaps => 'КАНАЛ НЕ ЗАНЯТ';

  @override
  String get notificationsDenied => 'Уведомления запрещены: в фоне сообщения не видны';

  @override
  String get deviceNotConfirmed => 'УПТС⁠-⁠РК1 не подтвердил приём';

  @override
  String get today => 'Сегодня';

  @override
  String get yesterday => 'Вчера';

  @override
  String get yourNameInChat => 'Ваше имя в чате';

  @override
  String get enterNewName => 'Введите новое имя';

  @override
  String currentName(String name) {
    return 'Текущее имя: $name';
  }

  @override
  String get exitTitle => 'Выйти из радиочата?';

  @override
  String get exitBodyAndroid => '«Выйти» — приложение закроется, соединение с УПТС⁠-⁠РК1 разорвётся, уведомление «Радиочат» будет снято, новые сообщения приходить не будут.\n\n«Свернуть» — приложение уйдёт в фон, связь с УПТС⁠-⁠РК1 сохранится, о новых сообщениях будут приходить уведомления.';

  @override
  String get exitBodyOther => 'Соединение с УПТС⁠-⁠РК1 будет закрыто, уведомления сняты, новые сообщения приходить не будут.';

  @override
  String get nameEmpty => 'Имя не может быть пустым';

  @override
  String get nameColon => 'Имя не может содержать двоеточие';

  @override
  String get nameStartsSystem => 'Имя не может начинаться с "System"';

  @override
  String nameReserved(String name) {
    return 'Имя "$name" зарезервировано';
  }

  @override
  String nameTooLongBytes(int bytes) {
    return 'Имя слишком длинное (до $bytes байт)';
  }

  @override
  String get send => 'Отправить';

  @override
  String get noLink => 'Нет связи с УПТС⁠-⁠РК1';

  @override
  String get inputHintClassic => 'Введите сообщение...';

  @override
  String get inputHint => 'Сообщение...';

  @override
  String get inputHintAir => 'Сообщение в эфир...';

  @override
  String get noMessagesClassic => 'Нет сообщений\nОтправьте первое сообщение';

  @override
  String get connectToDevice => 'Подключитесь к УПТС⁠-⁠РК1';

  @override
  String yourName(String name) {
    return 'Ваше имя: $name';
  }

  @override
  String get me => 'Я';

  @override
  String get airEmpty => 'Эфир пуст';

  @override
  String get airEmptyCaps => 'ЭФИР ПУСТ';

  @override
  String get noConnectionCaps => 'НЕТ ПОДКЛЮЧЕНИЯ';

  @override
  String get sendFirstAir => 'Отправьте первое сообщение в эфир';

  @override
  String get colorRed => 'Красный';

  @override
  String get colorOrange => 'Оранжевый';

  @override
  String get colorYellow => 'Жёлтый';

  @override
  String get colorGreen => 'Зелёный';

  @override
  String get colorLightBlue => 'Голубой';

  @override
  String get colorBlue => 'Синий';

  @override
  String get colorViolet => 'Фиолетовый';

  @override
  String get colorWhite => 'Белый';

  @override
  String get colorBlack => 'Чёрный';

  @override
  String get designClassic => 'Классика';

  @override
  String get designRacia => 'Рация';

  @override
  String get designEfir => 'Эфир';

  @override
  String get designMinimal => 'Минимал';

  @override
  String get notConnected => 'Не подключено';

  @override
  String get connectWifiHint => 'Подключитесь к Wi-Fi УПТС⁠-⁠РК1';

  @override
  String get wifiError => 'Ошибка получения Wi-Fi';

  @override
  String get deviceNetwork => 'Сеть УПТС⁠-⁠РК1';

  @override
  String get noConnectionSnack => 'Нет соединения с УПТС⁠-⁠РК1';

  @override
  String messageTooLongChars(int maxLength) {
    return 'Сообщение не длиннее $maxLength символов';
  }

  @override
  String get messageTooLongAir => 'Сообщение слишком длинное для передачи';

  @override
  String get sendFailed => 'Не удалось отправить';

  @override
  String nameTooLongChars(int maxLength) {
    return 'Имя не длиннее $maxLength символов';
  }

  @override
  String get websocketError => 'WebSocket ошибка';

  @override
  String get connectionClosedServer => 'Соединение закрыто сервером';

  @override
  String get connectionClosedHandshake => 'Соединение закрыто во время рукопожатия';

  @override
  String get connectFailed => 'Не удалось подключиться';

  @override
  String get openAction => 'Открыть';

  @override
  String get appUpdates => 'Обновления приложения';

  @override
  String get appUpdatesDescription => 'Уведомления о новых версиях и обновлениях в RuStore';

  @override
  String get appUpdatesDescriptionPush => 'Уведомления о новых версиях приложения в RuStore';

  @override
  String get chatMessages => 'Сообщения чата';

  @override
  String get chatMessagesSilent => 'Сообщения чата (без звука)';

  @override
  String get chatMessagesDescription => 'Входящие сообщения из эфира';

  @override
  String get updateAvailable => 'Доступно обновление';

  @override
  String get updateAvailableBody => 'Вышла новая версия приложения в RuStore.';

  @override
  String infoLoadFailed(String error) {
    return 'Не удалось загрузить info.json:\n$error';
  }

  @override
  String get systemChannelBusy => 'Канал занят, сообщение не отправлено';

  @override
  String get systemTxQueueBusy => 'Очередь передачи занята, сообщение не отправлено';

  @override
  String get systemTooFast => 'Слишком быстро';

  @override
  String get systemBclOn => 'BCL включен';

  @override
  String get systemBclOff => 'BCL выключен';

  @override
  String systemBclOnBy(String name) {
    return 'BCL включен оператором $name';
  }

  @override
  String systemBclOffBy(String name) {
    return 'BCL выключен оператором $name';
  }

  @override
  String get systemInvalidName => 'Недопустимое имя';

  @override
  String get systemMessageTooLongToTransmit =>
      'Сообщение слишком длинное для передачи';

  @override
  String get systemMessageTooLong => 'Сообщение слишком длинное';

  @override
  String get systemTransmitterUnavailable => 'Передатчик недоступен';

  @override
  String get systemOutOfMemory => 'Недостаточно памяти';

  @override
  String systemReceivedIncomplete(int received, int total) {
    return 'Сообщение из эфира принято не полностью (получено блоков: $received из $total)';
  }

}
