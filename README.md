# CANpro + цифровой двойник MatrixPanel

Набор для рабочего места, где одна и та же программа CANpro должна уметь
два разных дела:

* работать с настоящим анализатором **CANAnalyst-II** по USB;
* работать с **виртуальной шиной** — цифровым двойником панели, без
  железа на столе.

Оба варианта живут в одном `ControlCAN.dll`: он либо отдаёт вызовы
штатному драйверу ZLG, либо сам гоняет кадры по TCP. В списке устройств
CANpro они называются по-человечески: `Virtual bus (socketcand)` и
`CANAnalyst-II (USB)`.

## Состав

| Путь | Что это |
| --- | --- |
| `installer/CANPro Protocol Analysis Platform V1.50.zip` | официальный дистрибутив ZLG: `CANPro_Setup1.50.2.367.exe`, мануалы, плагины |
| `vendor/ControlCAN.hardware.dll` | штатный драйвер ZLG из этого дистрибутива (SHA-256 `6F497F47…`), его не трогаем |
| `bin/ControlCAN.dll` | наш шим вместо штатного `ControlCAN.dll` (x86, статический runtime) |
| `bin/ControlCAN.ini` | настройки шима: транспорт, адрес socketcand, журнал |
| `bin/cantype.ini` | список устройств CANpro с понятными названиями |
| `bin/shim_probe.exe` | проверка шима без CANpro (PASS/FAIL по шагам) |
| `install.ps1` | установка и откат: раскладывает файлы, делает бэкапы |
| `docs/protocols.md` | какие протоколы поддерживаются и какие можно добавить |

## Установка

1. Распакуйте `installer/CANPro Protocol Analysis Platform V1.50.zip` и
   запустите `CANPro_Setup1.50.2.367.exe`. Путь по умолчанию —
   `D:\Program Files (x86)\CANPro`.
2. Закройте CANpro и выполните из корня этого репозитория:

   ```
   powershell -ExecutionPolicy Bypass -File install.ps1
   ```

   Другая папка установки:

   ```
   powershell -ExecutionPolicy Bypass -File install.ps1 -CanProDir "C:\Program Files (x86)\CANPro"
   ```

3. Поднимите виртуальную шину (в проекте MatrixPanel): `twin_gui.py`, а для
   socketcand — ещё `socketcand_bridge.py --beacon-port 42999`.
4. Запустите CANpro, `Start System` → `Open Device`, выберите устройство,
   `Index` 0, 250 кбит/с → OK.

### Что именно патчится

`install.ps1` делает четыре вещи и всё обратимо:

1. останавливает запущенный `CANPro.exe`;
2. штатный `ControlCAN.dll` переименовывает в `ControlCAN.hardware.dll`
   (один раз, если файла ещё нет) — это и есть «настоящий» драйвер,
   который шим потом вызывает;
3. кладёт рядом `ControlCAN.dll` (шим), `ControlCAN.ini`, `shim_probe.exe`;
4. сохраняет исходный `cantype.ini` как `cantype.ini.orig` и подменяет его
   списком с двумя понятными названиями.

Откат:

```
powershell -ExecutionPolicy Bypass -File install.ps1 -Uninstall
```

`ControlCAN.hardware.dll` вернётся на место `ControlCAN.dll`,
`cantype.ini.orig` — на место `cantype.ini`; файлы шима удаляются.

## Настройка виртуальной шины

Файл `ControlCAN.ini` рядом с `ControlCAN.dll`:

```
[link]
mode=auto
transport=socketcand
address=127.0.0.1:29536
interface=can0
log=
```

| Ключ | Смысл |
| --- | --- |
| `mode` | `auto` — решает выбранное устройство; `twin` — всегда двойник; `hardware` — всегда железо |
| `transport` | `socketcand` (Kayak, порт моста 29536) или `slcan` (текст, порт двойника 29537) |
| `address` | `host:port` — локальный мост, локальный двойник или socketcand на другой машине, например `192.168.1.50:29536` |
| `interface` | имя шины в `< open ... >`, обычно `can0` |
| `log` | файл журнала кадров, пусто — не писать |

Переменные окружения (`MATRIX_TWIN_MODE`, `MATRIX_TWIN_TRANSPORT`,
`MATRIX_TWIN_SLCAN`, `MATRIX_TWIN_IFACE`, `MATRIX_TWIN_LOG`) перекрывают
файл — удобно для ярлыков и скриптов.

## Использование

* `Virtual bus (socketcand)` — кадры идут в двойник (или в socketcand по
  адресу из `ControlCAN.ini`). Скорость на двойнике не моделируется,
  фильтры приёмника не применяются: в CANpro видно всё, что шлёт панель.
* `CANAnalyst-II (USB)` — обычная работа с живым адаптером, включая
  фильтры, счётчики ошибок и всё остальное: вызовы уходят в
  `ControlCAN.hardware.dll` один в один.
* Без воткнутого адаптера второй пункт честно отвечает `Fail to open
  device.` — виртуальная шина туда не подставляется.

Проверка без CANpro (двойник должен быть запущен):

```
bin\shim_probe.exe bin\ControlCAN.dll
bin\shim_probe.exe bin\ControlCAN.dll --device-type 21 --expect-no-device
```

Первая проба открывает устройство, ждёт кадры двойника, отправляет `0x1A5`,
вторая — проверяет, что вызов дошёл до настоящего драйвера и тот отказал без
адаптера. Все шаги печатают PASS/FAIL.

Журнал: задайте `log=` в `ControlCAN.ini` (или `MATRIX_TWIN_LOG`) и смотрите
строки `open twin`, `init twin`, `rx`, `tx`, `open hardware refused`.

## Ограничения

* classic CAN, 2 канала; CAN FD в CANpro V1.50 нет и в шиме тоже;
* скорость/тайминги принимаются, но на двойнике не моделируются;
* настоящий socketcand на Linux пускает одного клиента на шину, поэтому
  второй канал может не открыться — для двух каналов нужен мост из проекта.

## Правовая заметка

`installer/` и `vendor/` — файлы ZLG (CANpro и драйвер ControlCAN), они
лежат здесь для внутреннего использования вместе с лицензией на CANpro.
`bin/` — наша сборка, исходник в проекте MatrixPanel:
`Shared/Tools/renode/vci_shim/controlcan_shim.c`.

## Протоколы

Подробно — в [docs/protocols.md](docs/protocols.md).
