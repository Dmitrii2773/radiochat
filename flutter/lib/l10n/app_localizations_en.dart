import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'RadioChat';

  @override
  String get deviceName => 'UPTS⁠-⁠RK1';

  @override
  String get appColor => 'App color';

  @override
  String get design => 'Design';

  @override
  String get changeName => 'Change name';

  @override
  String get aboutApp => 'About the app';

  @override
  String get exit => 'Exit';

  @override
  String get close => 'Close';

  @override
  String get languageAuto => 'Auto (device language)';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get minimize => 'Minimize';

  @override
  String get menu => 'Menu';

  @override
  String get soundOff => 'Mute sound';

  @override
  String get soundOn => 'Unmute sound';

  @override
  String get connect => 'Connect';

  @override
  String get noConnection => 'No connection';

  @override
  String get connecting => 'Connecting to UPTS⁠-⁠RK1...';

  @override
  String get connected => 'Connected to UPTS⁠-⁠RK1';

  @override
  String get channelBusy => 'Channel busy';

  @override
  String get channelBusyWait => 'Channel busy, please wait';

  @override
  String get channelFree => 'Channel free';

  @override
  String get channelBusyCaps => 'CH BUSY';

  @override
  String get channelFreeCaps => 'CH FREE';

  @override
  String get channelNotBusyCaps => 'CH FREE';

  @override
  String get notificationsDenied => 'Notifications are denied: messages are not visible in the background';

  @override
  String get deviceNotConfirmed => 'UPTS⁠-⁠RK1 did not confirm receipt';

  @override
  String get today => 'Today';

  @override
  String get yesterday => 'Yesterday';

  @override
  String get yourNameInChat => 'Your chat name';

  @override
  String get enterNewName => 'Enter a new name';

  @override
  String currentName(String name) {
    return 'Current name: $name';
  }

  @override
  String get exitTitle => 'Exit RadioChat?';

  @override
  String get exitBodyAndroid => '“Exit” closes the app, drops the connection to UPTS⁠-⁠RK1, removes the “RadioChat” notification, and new messages will not arrive.\n\n“Minimize” sends the app to the background; the connection to UPTS⁠-⁠RK1 stays up and new messages will arrive as notifications.';

  @override
  String get exitBodyOther => 'The connection to UPTS⁠-⁠RK1 will be closed, notifications removed, and new messages will not arrive.';

  @override
  String get nameEmpty => 'Name cannot be empty';

  @override
  String get nameColon => 'Name cannot contain a colon';

  @override
  String get nameStartsSystem => 'Name cannot start with "System"';

  @override
  String nameReserved(String name) {
    return 'Name "$name" is reserved';
  }

  @override
  String nameTooLongBytes(int bytes) {
    return 'Name is too long (up to $bytes bytes)';
  }

  @override
  String get send => 'Send';

  @override
  String get noLink => 'Not connected to UPTS⁠-⁠RK1';

  @override
  String get inputHintClassic => 'Enter a message...';

  @override
  String get inputHint => 'Message...';

  @override
  String get inputHintAir => 'Message on air...';

  @override
  String get noMessagesClassic => 'No messages\nSend the first message';

  @override
  String get connectToDevice => 'Connect to UPTS⁠-⁠RK1';

  @override
  String yourName(String name) {
    return 'Your name: $name';
  }

  @override
  String get me => 'Me';

  @override
  String get airEmpty => 'The channel is quiet';

  @override
  String get airEmptyCaps => 'CHANNEL IS QUIET';

  @override
  String get noConnectionCaps => 'NO CONNECTION';

  @override
  String get sendFirstAir => 'Send the first message on air';

  @override
  String get colorRed => 'Red';

  @override
  String get colorOrange => 'Orange';

  @override
  String get colorYellow => 'Yellow';

  @override
  String get colorGreen => 'Green';

  @override
  String get colorLightBlue => 'Light blue';

  @override
  String get colorBlue => 'Blue';

  @override
  String get colorViolet => 'Violet';

  @override
  String get colorWhite => 'White';

  @override
  String get colorBlack => 'Black';

  @override
  String get designClassic => 'Classic';

  @override
  String get designRacia => 'Radio';

  @override
  String get designEfir => 'Air';

  @override
  String get designMinimal => 'Minimal';

  @override
  String get notConnected => 'Not connected';

  @override
  String get connectWifiHint => 'Connect to the UPTS⁠-⁠RK1 Wi-Fi';

  @override
  String get wifiError => 'Failed to get Wi-Fi';

  @override
  String get deviceNetwork => 'UPTS⁠-⁠RK1 network';

  @override
  String get noConnectionSnack => 'No connection to UPTS⁠-⁠RK1';

  @override
  String messageTooLongChars(int maxLength) {
    return 'Message must be at most $maxLength characters';
  }

  @override
  String get messageTooLongAir => 'Message is too long to transmit';

  @override
  String get sendFailed => 'Failed to send';

  @override
  String nameTooLongChars(int maxLength) {
    return 'Name must be at most $maxLength characters';
  }

  @override
  String get websocketError => 'WebSocket error';

  @override
  String get connectionClosedServer => 'Connection closed by the server';

  @override
  String get connectionClosedHandshake => 'Connection closed during handshake';

  @override
  String get connectFailed => 'Failed to connect';

  @override
  String get openAction => 'Open';

  @override
  String get appUpdates => 'App updates';

  @override
  String get appUpdatesDescription => 'Notifications about new versions and updates in RuStore';

  @override
  String get appUpdatesDescriptionPush => 'Notifications about new app versions in RuStore';

  @override
  String get chatMessages => 'Chat messages';

  @override
  String get chatMessagesSilent => 'Chat messages (silent)';

  @override
  String get chatMessagesDescription => 'Incoming messages from the air';

  @override
  String get updateAvailable => 'Update available';

  @override
  String get updateAvailableBody => 'A new version of the app is available in RuStore.';

  @override
  String infoLoadFailed(String error) {
    return 'Failed to load info.json:\n$error';
  }

  @override
  String get systemChannelBusy => 'Channel busy, message not sent';

  @override
  String get systemTxQueueBusy => 'Transmit queue busy, message not sent';

  @override
  String get systemTooFast => 'Too fast';

  @override
  String get systemBclOn => 'BCL on';

  @override
  String get systemBclOff => 'BCL off';

  @override
  String systemBclOnBy(String name) {
    return 'BCL turned on by $name';
  }

  @override
  String systemBclOffBy(String name) {
    return 'BCL turned off by $name';
  }

  @override
  String get systemInvalidName => 'Invalid name';

  @override
  String get systemMessageTooLongToTransmit =>
      'Message too long to transmit';

  @override
  String get systemMessageTooLong => 'Message too long';

  @override
  String get systemTransmitterUnavailable => 'Transmitter unavailable';

  @override
  String get systemOutOfMemory => 'Out of memory';

  @override
  String systemReceivedIncomplete(int received, int total) {
    return 'Message received incompletely (blocks received: $received of $total)';
  }

}
