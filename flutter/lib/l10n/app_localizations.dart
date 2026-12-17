import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationsDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ru'),
    Locale('en'),
  ];

  /// No description provided for @appTitle.
  String get appTitle;

  /// No description provided for @deviceName.
  String get deviceName;

  /// No description provided for @appColor.
  String get appColor;

  /// No description provided for @design.
  String get design;

  /// No description provided for @changeName.
  String get changeName;

  /// No description provided for @aboutApp.
  String get aboutApp;

  /// No description provided for @exit.
  String get exit;

  /// No description provided for @close.
  String get close;

  /// No description provided for @languageAuto.
  String get languageAuto;

  /// No description provided for @cancel.
  String get cancel;

  /// No description provided for @save.
  String get save;

  /// No description provided for @minimize.
  String get minimize;

  /// No description provided for @menu.
  String get menu;

  /// No description provided for @soundOff.
  String get soundOff;

  /// No description provided for @soundOn.
  String get soundOn;

  /// No description provided for @connect.
  String get connect;

  /// No description provided for @noConnection.
  String get noConnection;

  /// No description provided for @connecting.
  String get connecting;

  /// No description provided for @connected.
  String get connected;

  /// No description provided for @channelBusy.
  String get channelBusy;

  /// No description provided for @channelBusyWait.
  String get channelBusyWait;

  /// No description provided for @channelFree.
  String get channelFree;

  /// No description provided for @channelBusyCaps.
  String get channelBusyCaps;

  /// No description provided for @channelFreeCaps.
  String get channelFreeCaps;

  /// No description provided for @channelNotBusyCaps.
  String get channelNotBusyCaps;

  /// No description provided for @notificationsDenied.
  String get notificationsDenied;

  /// No description provided for @deviceNotConfirmed.
  String get deviceNotConfirmed;

  /// No description provided for @today.
  String get today;

  /// No description provided for @yesterday.
  String get yesterday;

  /// No description provided for @yourNameInChat.
  String get yourNameInChat;

  /// No description provided for @enterNewName.
  String get enterNewName;

  /// No description provided for @currentName.
  String currentName(String name);

  /// No description provided for @exitTitle.
  String get exitTitle;

  /// No description provided for @exitBodyAndroid.
  String get exitBodyAndroid;

  /// No description provided for @exitBodyOther.
  String get exitBodyOther;

  /// No description provided for @nameEmpty.
  String get nameEmpty;

  /// No description provided for @nameColon.
  String get nameColon;

  /// No description provided for @nameStartsSystem.
  String get nameStartsSystem;

  /// No description provided for @nameReserved.
  String nameReserved(String name);

  /// No description provided for @nameTooLongBytes.
  String nameTooLongBytes(int bytes);

  /// No description provided for @send.
  String get send;

  /// No description provided for @noLink.
  String get noLink;

  /// No description provided for @inputHintClassic.
  String get inputHintClassic;

  /// No description provided for @inputHint.
  String get inputHint;

  /// No description provided for @inputHintAir.
  String get inputHintAir;

  /// No description provided for @noMessagesClassic.
  String get noMessagesClassic;

  /// No description provided for @connectToDevice.
  String get connectToDevice;

  /// No description provided for @yourName.
  String yourName(String name);

  /// No description provided for @me.
  String get me;

  /// No description provided for @airEmpty.
  String get airEmpty;

  /// No description provided for @airEmptyCaps.
  String get airEmptyCaps;

  /// No description provided for @noConnectionCaps.
  String get noConnectionCaps;

  /// No description provided for @sendFirstAir.
  String get sendFirstAir;

  /// No description provided for @colorRed.
  String get colorRed;

  /// No description provided for @colorOrange.
  String get colorOrange;

  /// No description provided for @colorYellow.
  String get colorYellow;

  /// No description provided for @colorGreen.
  String get colorGreen;

  /// No description provided for @colorLightBlue.
  String get colorLightBlue;

  /// No description provided for @colorBlue.
  String get colorBlue;

  /// No description provided for @colorViolet.
  String get colorViolet;

  /// No description provided for @colorWhite.
  String get colorWhite;

  /// No description provided for @colorBlack.
  String get colorBlack;

  /// No description provided for @designClassic.
  String get designClassic;

  /// No description provided for @designRacia.
  String get designRacia;

  /// No description provided for @designEfir.
  String get designEfir;

  /// No description provided for @designMinimal.
  String get designMinimal;

  /// No description provided for @notConnected.
  String get notConnected;

  /// No description provided for @connectWifiHint.
  String get connectWifiHint;

  /// No description provided for @wifiError.
  String get wifiError;

  /// No description provided for @deviceNetwork.
  String get deviceNetwork;

  /// No description provided for @noConnectionSnack.
  String get noConnectionSnack;

  /// No description provided for @messageTooLongChars.
  String messageTooLongChars(int maxLength);

  /// No description provided for @messageTooLongAir.
  String get messageTooLongAir;

  /// No description provided for @sendFailed.
  String get sendFailed;

  /// No description provided for @nameTooLongChars.
  String nameTooLongChars(int maxLength);

  /// No description provided for @websocketError.
  String get websocketError;

  /// No description provided for @connectionClosedServer.
  String get connectionClosedServer;

  /// No description provided for @connectionClosedHandshake.
  String get connectionClosedHandshake;

  /// No description provided for @connectFailed.
  String get connectFailed;

  /// No description provided for @openAction.
  String get openAction;

  /// No description provided for @appUpdates.
  String get appUpdates;

  /// No description provided for @appUpdatesDescription.
  String get appUpdatesDescription;

  /// No description provided for @appUpdatesDescriptionPush.
  String get appUpdatesDescriptionPush;

  /// No description provided for @chatMessages.
  String get chatMessages;

  /// No description provided for @chatMessagesSilent.
  String get chatMessagesSilent;

  /// No description provided for @chatMessagesDescription.
  String get chatMessagesDescription;

  /// No description provided for @updateAvailable.
  String get updateAvailable;

  /// No description provided for @updateAvailableBody.
  String get updateAvailableBody;

  /// No description provided for @infoLoadFailed.
  String infoLoadFailed(String error);

  /// No description provided for @systemChannelBusy.
  String get systemChannelBusy;

  /// No description provided for @systemTxQueueBusy.
  String get systemTxQueueBusy;

  /// No description provided for @systemTooFast.
  String get systemTooFast;

  /// No description provided for @systemBclOn.
  String get systemBclOn;

  /// No description provided for @systemBclOff.
  String get systemBclOff;

  /// No description provided for @systemBclOnBy.
  String systemBclOnBy(String name);

  /// No description provided for @systemBclOffBy.
  String systemBclOffBy(String name);

  /// No description provided for @systemInvalidName.
  String get systemInvalidName;

  /// No description provided for @systemMessageTooLongToTransmit.
  String get systemMessageTooLongToTransmit;

  /// No description provided for @systemMessageTooLong.
  String get systemMessageTooLong;

  /// No description provided for @systemTransmitterUnavailable.
  String get systemTransmitterUnavailable;

  /// No description provided for @systemOutOfMemory.
  String get systemOutOfMemory;

  /// No description provided for @systemReceivedIncomplete.
  String systemReceivedIncomplete(int received, int total);

}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(
        lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ru', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely\n'
      'an issue with the localizations generation tool. Please file an issue\n'
      'on GitHub with a reproducible sample app and the gen-l10n configuration\n'
      'that was used.');
}
