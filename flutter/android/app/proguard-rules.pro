# R8 в release-сборке вырезает сгенерированный класс Room-базы WorkManager
# (androidx.work.impl.WorkDatabase_Impl): Room грузит его только через
# reflection, прямых ссылок в коде нет. Без этих правил приложение падает
# на старте: "Failed to create an instance of androidx.work.impl.WorkDatabase".
# Debug-сборки не падают: там R8 не работает.
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class * extends androidx.room.RoomDatabase { *; }
-keep class androidx.room.** { *; }
-keep class androidx.work.** { *; }
