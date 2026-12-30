<div align="center">

# Русский Вайс-Сити — Живое ИИ-радио для GTA VI

**Русские ведущие, новости Вайс-Сити, погода и плавные музыкальные переходы поверх вашего плейлиста**

[![Release](https://img.shields.io/badge/release-v1.5.2-ff2e88?style=flat-square)](https://github.com/GabbyBoss/GTA6-Living-Vice-Mods/releases/tag/v1.5.2)
[![Platform](https://img.shields.io/badge/Windows-10%20%2F%2011%20x64-00b8d4?style=flat-square)](#требования-и-совместимость)
[![GPU Load](https://img.shields.io/badge/GPU%20load-0%25-2ecc71?style=flat-square)](#что-услышит-игрок)
[![License](https://img.shields.io/badge/license-MIT-6c757d?style=flat-square)](LICENSE)

[Что это за мод](#что-услышит-игрок) · [Геймплей](#-реальный-геймплей-в-gta-vi-106-1080p) · [Примеры озвучки](#примеры-озвучки) · [Установка](#установка) · [Удаление](#удаление) · [Совместимость](#требования-и-совместимость) · [Changelog](CHANGELOG.md) · [English](#english-summary)

<br>

<img src="assets/cover_ru_v2.jpg" alt="Промо-обложка мода Русский Вайс-Сити" width="820">

*Промо-арт проекта (не игровой скриншот). Реальное окно установщика показано ниже.*

<br>

### [Скачать установщик — RusskiyViceCity-v1.5.2-Installer.exe (36.7 МБ)](https://github.com/GabbyBoss/GTA6-Living-Vice-Mods/releases/download/v1.5.2/RusskiyViceCity-v1.5.2-Installer.exe)

<sub>Актуальная версия: **v1.5.2** · Всё внутри одного `.exe` · Работает в РФ без VPN и без API-ключей</sub>

</div>

---

## Что услышит игрок

Мод добавляет живых русских ведущих в радиовещание GTA VI поверх вашей обычной музыки — работает с **Яндекс Музыкой, Spotify, VK Музыкой, YouTube Music, Apple Music, SoundCloud, AIMP, foobar2000, VLC** и любым браузером на Windows.

- **Живой FM-ритм (~80% музыки):** ведущие выходят в эфир раз в 1–3 трека, не перебивая каждую песню.
- **Плавное приглушение музыки (ducking):** перед репликой громкость вашего плеера мягко снижается, а после окончания фразы возвращается обратно.
- **Объявление реальных треков:** ведущие называют именно ту песню и исполнителя, которые сейчас играют в плеере.
- **Контекст игрового мира:** при наличии телеметрии `vise.log` ведущие учитывают текущую погоду (солнце, дождь, ливень, ветер) и игровое время в Вайс-Сити.
- **Только вселенная GTA VI:** короткие сводки *Weazel News* и реклама игровых брендов (*eCola, Sprunk, Burger Shot, Cluckin' Bell, Ammu-Nation*) со встроенным фильтром лора и защитой от повторов.
- **0% нагрузки на видеокарту:** весь звук и мастеринг работают на CPU, FPS в игре не снижается. При потере интернета музыка продолжает играть без сбоев.

---

## 🎬 Реальный геймплей в GTA VI (1:06, 1080p)

Живая запись поездки по Вайс-Сити с работающим ИИ-радио: плавный ducking музыки, объявление реального трека, озвучка погоды и игрового времени прямо в эфире.

👉 **[Смотреть / скачать видео-демо — RusskiyViceCity_Gameplay_Demo.mp4 (1080p, 1:06)](https://github.com/GabbyBoss/GTA6-Living-Vice-Mods/releases/download/v1.5.1/RusskiyViceCity_Gameplay_Demo.mp4)**

---

## Примеры озвучки

В примерах ниже слышен реальный радио-переход: **Трек A → плавное затухание под ведущего → вступает Трек B**.

| Режим голосов | Нужен ли VPN / API-ключ | Аудио-пример (MP3) |
|---|---|---|
| **Бесплатные голоса (Microsoft Edge)** | **Нет** — без ключей и без VPN | [Слушать пример (Edge-TTS + музыка)](https://raw.githubusercontent.com/GabbyBoss/GTA6-Living-Vice-Mods/main/assets/demos/demo_02_free_edge_no_vpn_music.mp3) |
| **Готовые живые голоса (Fish Audio)** | **Без VPN** — бесплатный ключ Fish Audio | [Слушать пример (Fish Audio + объявление трека)](https://raw.githubusercontent.com/GabbyBoss/GTA6-Living-Vice-Mods/main/assets/demos/demo_01_builtin_voices_music.mp3) |
| **Уникальные ИИ-диалоги (Google Gemini + Fish Audio)** | **В РФ нужен VPN** (опционально) | [Слушать пример (ИИ-подводка + переход)](https://raw.githubusercontent.com/GabbyBoss/GTA6-Living-Vice-Mods/main/assets/demos/demo_03_google_ai_dialogue_music.mp3) |

---

## Окно установщика и настройки

<div align="center">
  <img src="assets/installer_gui.png" alt="Реальный скриншот окна установщика RusskiyViceCity-v1.5.2-Installer.exe" width="540">
</div>

Прямо в окне установщика настраиваются:
- **Папка со сборкой GTA VI** — автоматический поиск всех установленных сборок (или ручной выбор через «Добавить папку...»).
- **Режим голосов:**
  1. **Готовые живые голоса ведущих** — эталоны уже вшиты в установщик (бесплатный ключ [Fish Audio](https://fish.audio/app/api-keys/), работает в РФ без VPN).
  2. **Свои голоса** — выберите 1–2 записи по 10–30 секунд в `.wav` или `.flac`, и радио заговорит вашим голосом или голосом друзей *(ключ Fish Audio, без VPN)*.
  3. **Бесплатные русские голоса Microsoft Edge** — запуск сразу, без ключей и без VPN.
- **Формат эфира и имена:** один ведущий (соло) или дуэт с соведущей, плюс любые имена ведущему и соведущей.
- **Уникальные ИИ-диалоги через Google Gemini:** отдельная опциональная галочка *(в РФ для получения и работы ключа [Google AI Studio](https://aistudio.google.com/apikey) нужен VPN; без галочки мод полноценно работает без VPN)*.
- **Источник музыки:** автоопределение любого активного плеера Windows или привязка к конкретному сервису.

---

## Установка

1. Скачайте [**RusskiyViceCity-v1.5.2-Installer.exe**](https://github.com/GabbyBoss/GTA6-Living-Vice-Mods/releases/download/v1.5.2/RusskiyViceCity-v1.5.2-Installer.exe) (36.7 МБ) и запустите его.
2. Отметьте нужную сборку GTA VI, выберите голоса, имена, формат эфира и источник музыки.
   - Ничего заранее устанавливать не нужно: установщик сам проверит и при необходимости установит **VISE 0.9.5 (MIT)**, игровые ASI-плагины радиостанции, иконку станции, Microsoft Visual C++ x64, портативный Python 3.11 и все библиотеки.
   - Все существующие файлы в папке игры сохраняются с резервной копией `.bak`, ваши `vise.ini` и `yandex_radio.toml` не перезаписываются.
   - API-ключи (если вы их указали) сохраняются **только локально** на вашем ПК в `%LOCALAPPDATA%\RusskiyViceCityRadio\radio\.env`.
3. Включите плейлист в любимом плеере, запустите ярлык **«Русский Вайс-Сити — Радио (GTA VI)»** (`RusskiyViceCity-Radio.exe`) на рабочем столе и заходите в GTA VI.

## Как пользоваться в игре (пошагово)

1. **Откройте ваш музыкальный плеер** (Яндекс Музыка, Spotify, VK Музыка, YouTube Music, Apple Music, AIMP, VLC или вкладку браузера) и **включите воспроизведение трека / плейлиста**. Не закрывайте плеер — он должен оставаться открытым в фоне (компаньон считывает текущий трек через Windows Media Control / SMTC).
2. **Запустите ярлык «Русский Вайс-Сити — Радио (GTA VI)»** (`RusskiyViceCity-Radio.exe`) на рабочем столе. Программа работает тихо в фоне и сама подключается к запущенной игре.
3. **Зайдите в GTA VI, сядьте в машину и включите радиостанцию «Русский Вайс-Сити»** (станция с иконкой неонового заката).
4. **Наслаждайтесь эфиром:** музыка из вашего плеера звучит прямо в игре, а каждые **1–3 трека** плавно приглушается, когда в эфир выходят ведущие с объявлением трека, игровым временем Вайс-Сити, прогнозом погоды, дуэтами и новостями.

> **Полезно знать:**
> - **Десктопная Яндекс Музыка** интегрируется прямо в магнитолу машины и показывает трек в колесе радио, а **браузеры / Spotify / VK / YouTube Music / Apple Music / AIMP** работают через Windows SMTC с плавным приглушением звука и живыми ведущими при запущенном ярлыке `RusskiyViceCity-Radio.exe`.
> - На паузе, в меню или когда радио в машине выключено — ведущие автоматически молчат и не перебивают кат-сцены.
> - В режиме без **Google Gemini AI** (встроенные голоса Edge-TTS или Fish Audio) всё работает **в РФ полностью без VPN**. Если вы включили галочку **Google Gemini AI** для уникальных ИИ-диалогов — держите включённым VPN.

---

## Удаление

Чтобы полностью удалить мод:
1. Удалите папку `%LOCALAPPDATA%\RusskiyViceCityRadio` и ярлык **«Русский Вайс-Сити — Радио (GTA VI)»** с рабочего стола.
2. В папке `scripts` вашей сборки GTA VI удалите файлы `vicefm.luau`, `vi_radio_icon.luau`, `vi_radio_sunset.png`, `gta6_mods_config.json` (при наличии `.bak`-копий можно вернуть их обратно).

---

## Требования и совместимость

| Параметр | Поддержка |
|---|---|
| **ОС** | Windows 10 / 11 (64-bit) |
| **Сборки GTA VI (VISE)** | VODKA (любые версии), Vodka Continued, Tequila, Americas, Suite Hub |
| **Источники музыки** | Яндекс Музыка, Spotify, VK Музыка, YouTube Music, Apple Music, SoundCloud, AIMP, foobar2000, VLC, браузеры (через Windows SMTC) |
| **Зависимости** | Всё встроено в установщик (портативный Python 3.11, библиотеки, VISE 0.9.5, ASI-плагины) |
| **Исходный код** | Полностью открыт: [`installer/SetupGUI.cs`](installer/SetupGUI.cs), [`installer/RadioLauncher.cs`](installer/RadioLauncher.cs), [`radio/`](radio/) |

---

## Публикации и ссылки

- **GitHub Releases (актуальная версия и архив релизов):** [Releases](https://github.com/GabbyBoss/GTA6-Living-Vice-Mods/releases)
- **История изменений:** [CHANGELOG.md](CHANGELOG.md)
- **PlayGround.ru:** [Страница мода на PlayGround.ru](https://www.playground.ru/gta_6/file/gta_6_russkij_vajs_siti_zhivoe_russkoe_ii_radio_dlya_vseh_pleerov-1903880)
- **LibertyCity.ru:** [Страница мода на LibertyCity.ru](https://libertycity.ru/files/gta-6/251796-russkijj-vajjs-siti-v1-5-1-zhivoe-ii.html)
- **Сообщить об ошибке / предложить идею:** [GitHub Issues](https://github.com/GabbyBoss/GTA6-Living-Vice-Mods/issues)

---

## English Summary

**Russkiy Vice City** is an open-source live Russian AI radio companion for **GTA VI (VISE / VODKA / Vodka Continued / Tequila / Americas / Suite Hub)** on Windows 10/11 x64.

- Works alongside **any Windows music player** (Spotify, Yandex Music, YouTube Music, Apple Music, VK Music, SoundCloud, AIMP, browsers) via Windows SMTC with smooth cosine audio ducking and **0% GPU overhead**.
- Announces the actual playing track & artist every 1–3 songs, reacts to in-game Vice City weather and time (`vise.log`), and mixes in GTA-universe *Weazel News* bulletins and commercials.
- **Single-file Windows GUI installer** (`RusskiyViceCity-v1.5.2-Installer.exe`, 36.7 MB) bundles portable Python 3.11, all dependencies, MIT-licensed VISE 0.9.5 core, and radio plugins. Supports free no-key **Microsoft Edge-TTS**, **Fish Audio** (built-in or custom `.wav`/`.flac` voice cloning), solo/duet toggle, customizable host names, and optional **Google Gemini** AI dialogues.

Licensed under the [MIT License](LICENSE).
