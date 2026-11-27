# OpenHack → Android arm64: состояние порта

## Что сделано (файлы в этом каталоге)

| Файл | Назначение |
|---|---|
| `src/shared/platform/android/android.hpp` / `.cpp` | Полный Android-слой платформы: пути, `mprotect`-патчи памяти, `dl_iterate_phdr` вместо `GetModuleHandle`, версия игры из Geode, таблица кейкодов, эмуляция `pressKey` через `dlsym` в `libcocos2dcpp.so`, тач-состояние |
| `src/shared/platform/platform.hpp` | Убран `#error "Android is not supported yet"` |
| `src/geode/hooks/KeyboardDispatcher.cpp` | Фидит состояния клавиш из `CCKeyboardDispatcher::dispatchKeyboardMSG` (на Android нет `GetAsyncKeyState`) |
| `src/geode/hooks/EGLViewTouch.cpp` | Фидит тач из `CCEGLViewProtocol::handleTouches*` (все пальцы) |
| `libs/discord-rpc-stub/discord_rpc.h` | Заглушка discord-rpc (Win32 IPC на Android нет), хак остаётся в меню как no-op |
| `CMakeLists.android.txt` | Сборка под NDK r29, `arm64-v8a`, `android-23`: убраны glfw / glew / curl / minhook / opengl32, добавлены GLESv3 + EGL + android + log, `IMGUI_IMPL_OPENGL_ES3=1` |
| `mod.android.json` | `gd: { win, android64 }`, geode 4.0.0 |
| `build_android.sh` | Termux-скрипт: проверка NDK/SDK, докачка сабмодулей через jsDelivr, `cmake -G Ninja`, упаковка `.geode` |

Хорошая новость из разбора: `src/shared/**` и `src/geode/**` **не содержат** вызовов glfw / Win32 / glew / DX11 — вся платформенная зависимость была заперта в `platform/win32`, `libs/` и `imgui-cocos`. Поэтому порт — это платформенный слой (готов) + GLES-бэкенд ImGui.

## Что ещё нужно дописать перед рабочей сборкой

1. **GLES-бэкенд ImGui.** `Prevter/gd-imgui-cocos` рисует через desktop GL (GLSL 120/130) и GLFW-ввод. Нужен свой `imgui-cocos` для Android: шейдеры `#version 300 es`, `glBindVertexArray` через GLES3, ввод из `utils::getTouchState()` + `ImGui::GetIO().AddMouseButtonEvent/AddMousePosEvent`. Файл-точка входа: `src/shared/platform/android/gles_backend.cpp` (создаётся поверх `ImGui_ImplOpenGL3_Init`).
2. **Меню по тапу.** `menu/keybinds.cpp` завязан на клавиши: на Android нужен плавающий тач-триггер (кнопка "OH" поверх геймплея) + запись тач-жеста вместо нажатия клавиши.
3. **`shortcuts`** — `pressKey` уже работает через `dlsym`, но проверить имя символа в конкретной `libcocos2dcpp.so` (`nm -D`).
4. **Discord RPC** — оставить выключенным в UI (или спрятать пункт под `#ifndef PLATFORM_ANDROID`).

## Почему сборка на этом устройстве пока не запускается

- В `/data/local/tmp/tc` лежат только бинарники `clang` (21.0.0, r563880c) и `ld.lld`. **Нет sysroot**: нет `crti.o`, `crtbeginS.o`, `libc`, `libc++` — линковка падает (`unable to find library -lc`). Нужен полный NDK r29 (≈1 ГБ zip → ≈4.5 ГБ распакованного).
- Нет Geode SDK с поддержкой Android (даёт `setup_geode_mod`, `Geode/` заголовки, `libGeodeLoader`).
- Свободно **1.8 ГБ из 105** — под NDK + SDK + build нужно ~6–8 ГБ.
- Termux не установлен (`/data/data/com.termux` отсутствует), `cmake`/`ninja`/`git` недоступны. GitHub отдаёт 403, источники качались через jsDelivr.

## Порядок запуска, когда место и тулчейн появятся

```bash
pkg install clang cmake ninja zip curl python
export ANDROID_NDK=$HOME/android-ndk-r29
export GEODE_SDK=$HOME/geode-sdk        # SDK с android-поддержкой
bash build_android.sh
# готовый файл: prevter.openhack.android-arm64.geode
```
