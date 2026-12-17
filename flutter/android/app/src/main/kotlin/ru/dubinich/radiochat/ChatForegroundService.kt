package ru.dubinich.radiochat

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper

// Пока сервис на переднем плане, ОС не замораживает процесс при погашенном
// экране: WebSocket к ESP32 продолжает читать кадры, а WifiLock не даёт
// уснуть самому радиомодулю Wi-Fi
class ChatForegroundService : Service() {

    private var wifiLock: WifiManager.WifiLock? = null
    // Связь подтверждает только Dart-движок через setServiceConnected():
    // до этого уведомление не имеет права обещать работающий чат
    private var connected = false

    override fun onCreate() {
        super.onCreate()
        instance = this

        val wifiManager =
            applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
        // WIFI_MODE_FULL_HIGH_PERF устарел с API 29 и там игнорируется
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            WifiManager.WIFI_MODE_FULL_LOW_LATENCY
        } else {
            @Suppress("DEPRECATION")
            WifiManager.WIFI_MODE_FULL_HIGH_PERF
        }
        val lock = wifiManager.createWifiLock(mode, WIFI_LOCK_TAG)
        lock.setReferenceCounted(false)
        lock.acquire()
        wifiLock = lock
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_EXIT) {
            exiting = true
            stopWithNotifications()
            return START_NOT_STICKY
        }

        createNotificationChannel()
        createAlertChannel()

        // Умирающий Dart-движок (опрос платы раз в 2 с) успевает поднять сервис
        // уже после «Выйти» — тогда сразу гасим его снова. startForeground
        // обязателен: иначе система убьёт процесс за неответ на
        // startForegroundService()
        if (exiting) {
            startForegroundNotification(false)
            stopWithNotifications()
            return START_NOT_STICKY
        }

        // intent == null — сервис поднят системой после убийства процесса:
        // Dart-движка нет, значит и связи нет
        if (intent == null) {
            desiredConnected = false
        }

        // Создание сервиса асинхронно: setConnected() мог прийти до onCreate,
        // когда instance ещё пуст
        connected = desiredConnected

        startForegroundNotification(connected)

        // Если систему всё же заставят убить процесс, сервис поднимется снова
        return START_STICKY
    }

    private fun startForegroundNotification(isConnected: Boolean) {
        val notification = buildNotification(isConnected)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    // Смахнули из недавних: Dart-движок уничтожен вместе с активностью,
    // а вместе с ним и WebSocket — уведомление не должно врать о связи
    override fun onTaskRemoved(rootIntent: Intent?) {
        // Задача снимается и по кнопке «Выйти» — там пользователь ушёл
        // сознательно; heads-up без связи тоже был бы ложной тревогой
        if (connected && !exiting) {
            updateNotification(false)
            showAlert()
        }
        super.onTaskRemoved(rootIntent)
    }

    // Постоянное уведомление тихое: о разрыве после смахивания сообщаем
    // отдельным heads-up по каналу с высокой важностью
    private fun showAlert() {
        createAlertChannel()

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, ALERT_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
                .setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_SOUND or Notification.DEFAULT_VIBRATE)
        }

        val texts = texts()
        builder
            .setContentTitle(texts.alertTitle)
            .setContentText(texts.alertText)
            .setSmallIcon(android.R.drawable.stat_notify_error)
            .setAutoCancel(true)

        // Статус в шторке несёт постоянное уведомление, поэтому heads-up
        // снимается сам, успев показаться и прозвенеть
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            builder.setTimeoutAfter(ALERT_TIMEOUT_MS)
        }

        val notification = builder.build()

        notificationManager().notify(ALERT_NOTIFICATION_ID, notification)
    }

    private fun cancelAlert() {
        notificationManager().cancel(ALERT_NOTIFICATION_ID)
    }

    private fun stopWithNotifications() {
        desiredConnected = false
        // Сначала гасим экран приложения: живой Dart-движок продолжал бы
        // опрос платы и поднял бы сервис обратно
        MainActivity.closeApp()
        // cancelAll: вместе с уведомлениями сервиса снимается и уведомление
        // о входящем сообщении, которое показывает Dart (свой id)
        notificationManager().cancelAll()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
        scheduleProcessKill()
    }

    private fun notificationManager(): NotificationManager =
        getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun openIntent(): PendingIntent = PendingIntent.getActivity(
        this,
        0,
        Intent(this, MainActivity::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun updateNotification(isConnected: Boolean) {
        // После «Выйти» уведомление возвращать нельзя: закрываемый Dart-движок
        // ещё присылает setServiceConnected(false) из своего dispose()
        if (exiting) return
        connected = isConnected
        desiredConnected = isConnected
        if (isConnected) {
            cancelAlert()
        }
        notificationManager().notify(NOTIFICATION_ID, buildNotification(isConnected))
    }

    private fun buildNotification(isConnected: Boolean): Notification {
        val contentIntent = openIntent()

        val exitIntent = PendingIntent.getService(
            this,
            1,
            Intent(this, ChatForegroundService::class.java).setAction(ACTION_EXIT),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        val texts = texts()
        val text = if (isConnected) texts.textConnected else texts.textDisconnected
        val title = if (isConnected) texts.titleConnected else texts.titleDisconnected

        builder
            .setContentTitle(title)
            .setContentText(text)
            .setSmallIcon(android.R.drawable.stat_sys_data_bluetooth)
            .setContentIntent(contentIntent)
            .setOngoing(true)

        @Suppress("DEPRECATION")
        builder
            .addAction(android.R.drawable.ic_menu_view, texts.open, contentIntent)
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, texts.exit, exitIntent)

        return builder.build()
    }

    override fun onDestroy() {
        instance = null
        cancelAlert()
        wifiLock?.let {
            if (it.isHeld) {
                it.release()
            }
        }
        wifiLock = null
        super.onDestroy()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return

        val manager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        // Повторное создание с тем же id обновляет имя и описание канала:
        // так они следуют за языком приложения
        val texts = texts()
        val channel = NotificationChannel(
            CHANNEL_ID,
            texts.channelName,
            // Постоянное уведомление сервиса не должно звучать: звук идёт
            // по каналу входящих сообщений
            NotificationManager.IMPORTANCE_LOW,
        )
        channel.description = texts.channelDescription
        manager.createNotificationChannel(channel)
    }

    private fun createAlertChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return

        val manager = notificationManager()

        val texts = texts()
        val channel = NotificationChannel(
            ALERT_CHANNEL_ID,
            texts.alertChannelName,
            NotificationManager.IMPORTANCE_HIGH,
        )
        channel.description = texts.alertChannelDescription
        channel.enableVibration(true)
        manager.createNotificationChannel(channel)
    }

    // Тексты уведомления на языке приложения: ручной выбор «Язык / Language»
    // (SharedPreferences Flutter: файл FlutterSharedPreferences, ключ с
    // префиксом flutter.) важнее языка телефона; авто — язык телефона,
    // для остальных языков английский, как в localeResolutionCallback
    private data class Texts(
        val titleConnected: String,
        val titleDisconnected: String,
        val textConnected: String,
        val textDisconnected: String,
        val open: String,
        val exit: String,
        val alertTitle: String,
        val alertText: String,
        val channelName: String,
        val channelDescription: String,
        val alertChannelName: String,
        val alertChannelDescription: String,
    )

    private fun texts(): Texts {
        val choice = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.app_language", "auto")
        val language = when (choice) {
            "ru", "en" -> choice
            else -> {
                val locale = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    resources.configuration.locales[0]
                } else {
                    @Suppress("DEPRECATION")
                    resources.configuration.locale
                }
                if (locale?.language == "ru") "ru" else "en"
            }
        }
        return if (language == "ru") {
            Texts(
                titleConnected = "Радиочат активен",
                titleDisconnected = "Радиочат приостановлен",
                textConnected = "Соединение с УПТС⁠-⁠РК1 поддерживается",
                textDisconnected = "Соединение с УПТС⁠-⁠РК1 отсутствует — откройте приложение",
                open = "Открыть",
                exit = "Выйти",
                alertTitle = "Радиочат прерван",
                alertText = "Приложение закрыто, связь приостановлена",
                channelName = "Соединение с УПТС⁠-⁠РК1",
                channelDescription = "Держит соединение с платой при погашенном экране",
                alertChannelName = "Прерывание радиочата",
                alertChannelDescription = "Сообщает, что чат перестал принимать сообщения",
            )
        } else {
            Texts(
                titleConnected = "RadioChat active",
                titleDisconnected = "RadioChat paused",
                textConnected = "Connection to UPTS⁠-⁠RK1 is up",
                textDisconnected = "No connection to UPTS⁠-⁠RK1 — open the app",
                open = "Open",
                exit = "Exit",
                alertTitle = "RadioChat interrupted",
                alertText = "The app was closed, connection paused",
                channelName = "UPTS⁠-⁠RK1 connection",
                channelDescription = "Keeps the connection to the device with the screen off",
                alertChannelName = "RadioChat interruption",
                alertChannelDescription = "Reports that the chat stopped receiving messages",
            )
        }
    }

    companion object {
        private const val CHANNEL_ID = "chat_connection"
        private const val ALERT_CHANNEL_ID = "chat_alert"
        private const val NOTIFICATION_ID = 1
        private const val ALERT_NOTIFICATION_ID = 2
        private const val ALERT_TIMEOUT_MS = 7_000L
        const val ACTION_EXIT = "ru.dubinich.radiochat.ACTION_EXIT"
        private const val WIFI_LOCK_TAG = "radiochat:wifi"

        // Сервис живёт в том же процессе, что и активность: текст уведомления
        // обновляем напрямую, а не через startService — из фона его не вызвать
        private var instance: ChatForegroundService? = null

        // Последнее состояние, о котором сообщил Dart-движок: сервис может
        // ещё не существовать, а после запуска уведомление должно совпадать
        // с реальной связью
        private var desiredConnected = false

        // Выход по кнопке «Выйти» уже начат
        private var exiting = false

        // Новый запуск приложения отменяет режим выхода
        fun clearExitState() {
            exiting = false
            killHandler.removeCallbacks(killRunnable)
        }

        // Единая точка выхода для AppBar «Выйти». Если сервис жив — гасим его
        // напрямую (без startService ради ACTION_EXIT: из фона он может
        // бросить IllegalStateException). Если сервиса нет — не создаём его
        // только чтобы убить, а закрываем активность и процесс сразу
        fun requestExit(context: Context) {
            exiting = true
            desiredConnected = false
            val service = instance
            if (service != null) {
                service.stopWithNotifications()
                return
            }
            MainActivity.closeApp()
            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.cancelAll()
            scheduleProcessKill()
        }

        // Процесс убиваем отложенно, чтобы finishAndRemoveTask/stopSelf и ответ
        // MethodChannel успели дойти до системы. Иначе Android держит процесс
        // в кэше и «Выйти» выглядит как сворачивание
        private const val KILL_DELAY_MS = 300L
        private val killHandler = Handler(Looper.getMainLooper())
        private val killRunnable = Runnable {
            android.os.Process.killProcess(android.os.Process.myPid())
        }

        private fun scheduleProcessKill() {
            killHandler.removeCallbacks(killRunnable)
            killHandler.postDelayed(killRunnable, KILL_DELAY_MS)
        }

        fun setConnected(isConnected: Boolean) {
            if (exiting) return
            desiredConnected = isConnected
            instance?.updateNotification(isConnected)
        }

        // Язык приложения сменился при живом сервисе: перерисовать
        // уведомление и имена каналов на новом языке
        fun refreshNotification() {
            if (exiting) return
            val service = instance ?: return
            service.createNotificationChannel()
            service.createAlertChannel()
            service.updateNotification(service.connected)
        }
    }
}
