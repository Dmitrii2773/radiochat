#pragma once
#include <stddef.h>
#include <stdbool.h>
#include "freertos/FreeRTOS.h"
#include "freertos/queue.h"

#include "wifi_common.h"

/* Элемент очереди на передачу в эфир.
   air_text — "<from>: <text>" для эфира.
   echo_text — "<id>:<text>" для WebSocket-рассылки в момент старта
   передачи; NULL — источник без эха (POST /send, консоль).
   from — имя отправителя для эха.
   Все строки выделены в куче, владение переходит к tx_task. */
typedef struct {
    char *air_text;
    char *echo_text;
    char from[WS_NAME_MAX + 1];
} tx_queue_item_t;

/* Initialize Wi-Fi AP, HTTP and WebSocket servers. */
void wifi_link_init(void);

/* Get the FreeRTOS queue used to feed messages to the AFSK transmitter. */
QueueHandle_t wifi_link_get_tx_queue(void);

/* Broadcast "from:<id>:text" (or legacy "from:text") to all connected
   WebSocket clients. The [text] argument may contain the id prefix. */
void wifi_link_broadcast(const char *from, const char *text);

/* Send a "System:<text>" notice to all clients without storing it in history. */
void wifi_link_notify_all(const char *text);

/* True if the resulting "from:id:text" (id may be NULL/empty) fits one WS frame.
   Single limit for HTTP, WS and the client (kMaxFrameBytes). */
bool wifi_link_message_fits(const char *from, const char *id, const char *text);

// BCL (Busy Channel Lockout): переключение текстовыми командами.
// Флаг хранится в NVS (переживает перезагрузку), по умолчанию включён.
// Загружается в wifi_link_init(), после nvs_flash_init().
typedef enum {
    BCL_CMD_NONE = 0,   // не команда
    BCL_CMD_TOGGLE,     // переключить BCL
    BCL_CMD_STATUS,     // запросить состояние BCL
    BCL_CMD_ENABLE,     // включить BCL (только консоль)
    BCL_CMD_DISABLE,    // выключить BCL (только консоль)
} bcl_cmd_t;

// true, если BCL сейчас включён.
bool bcl_is_enabled(void);

// Загрузить флаг из NVS (нет записи — остаётся включён).
void bcl_load(void);

// Точное совпадение с командой переключения или запроса состояния после
// отрезания пробелов по краям; сравнение не префиксное: команда запроса
// не срабатывает как тоггл.
bcl_cmd_t bcl_parse_command(const char *text);

// Выполнить команду: тоггл переворачивает флаг, включение/выключение ставят
// его явно; все три сохраняют в NVS, логируют и уведомляют всех клиентов
// «BCL включен/выключен оператором <from>»; запрос состояния возвращает
// текст «BCL включен» / «BCL выключен» (NULL для остальных).
// `from` — имя оператора, может быть NULL.
const char *bcl_apply_command(bcl_cmd_t cmd, const char *from);

// То же для команд консоли: bcl, bcl on, bcl off, bcl?.
bcl_cmd_t bcl_parse_console_command(const char *text);
