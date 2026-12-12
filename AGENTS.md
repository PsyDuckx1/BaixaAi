# BaixaAi — Guia Rápido do Projeto (Leitura Obrigatória e Econômica)

Stack: **Flutter (Dart)** + **Android nativo (Kotlin)** com `youtubedl-android` (`yt-dlp` + `ffmpeg` embutidos no APK).

## Ambiente e Comandos (NÃO varrer o sistema)

- **Flutter CLI:** `C:\src\flutter\bin\flutter.bat` *(não está no `PATH` — nunca busque `flutter.bat` pelo sistema; use este caminho direto).*
- **Validação padrão antes de concluir:**
  ```powershell
  C:\src\flutter\bin\flutter.bat analyze
  C:\src\flutter\bin\flutter.bat test
  ```
- **Build de APK / Gradle:** **não** execute `flutter build apk` ou `./gradlew` a menos que o usuário peça explicitamente (o build oficial fica em `.github/workflows/build-android-apk.yml`).

## Regras para Economizar Tokens e Tempo

1. **Escopo mínimo:** leia este arquivo e apenas o **Pacote alvo** da `SPEC` vigente (`SPEC_V1_2.md`). Não varra o repositório inteiro nem leia arquivos fora do pacote.
2. **Arquivos grandes (> 400 linhas) — NUNCA leia inteiro:** use `rg -n` / `Select-String` para localizar a função/bloco e leia apenas `100–150` linhas:
   - `lib/screens/home_screen.dart`
   - `lib/screens/settings_screen.dart`
   - `android/app/src/main/kotlin/com/socialdownloader/app/FloatingBubbleService.kt`
   - `android/app/src/main/kotlin/com/socialdownloader/app/DownloadService.kt`
   - `android/app/src/main/kotlin/com/socialdownloader/app/ShareReceiverActivity.kt`
3. **Pacotes enxutos:** ao propor ou dividir trabalho, mantenha **3 a 5 arquivos por pacote** (separando Nativo Kotlin, Models/Services e UI quando possível).

## Padrões Obrigatórios do Projeto

- **UI e Tema:** Material 3 com **Modo Claro por padrão** (`#F6F6FA`) e opção **Midnight Purple** (`#0D0A14`) ou **Sistema** (`lib/theme/app_theme.dart` / `ThemeTokens.kt`), logo vetorial **B Traço Único** (`BrandLogo` + Adaptive Icon + drawables nativos) e `SplashScreen` animada respeitando o último tema salvo sem flash de cor.
- **Motor local:** download 100% local no Android via `MethodChannel` (`com.socialdownloader/ytdlp`) e `EventChannel` (`com.socialdownloader/ytdlp_progress`), incluindo preview real (`getInfo`), seleção de qualidade (`res:`) e modo **Só para enviar** (cache temporário 1h + `FileProvider`).
- **Share Intent (`ACTION_SEND`):** abre mini overlay transparente (`ShareReceiverActivity`) sobre o app atual, dispara o download em background e fecha automaticamente sem tirar o usuário da rede social.
- **Acesso Rápido flutuante (`SYSTEM_ALERT_WINDOW` + Foreground Service):** **opcional**, controlado por toggle nas configurações e pelo atalho na `HomeScreen`.
- **URLs:** sempre limpar parâmetros de rastreio (`?s=`, `igsh=`, etc.) antes de passar ao `yt-dlp` (`url_sanitizer.dart` / `UrlSanitizer.kt`).

## Mapa Direto de Arquivos

- **Dart (`lib/`):**
  - `main.dart` — leitura inicial de tema, `BaixaAiApp` e transição Splash → Home
  - `theme/` — `app_theme.dart` (tokens Modo Claro e Midnight Purple)
  - `models/` — `app_settings.dart`, `download_item.dart`, `media_format.dart`
  - `services/` — `downloader_service.dart`, `storage_service.dart`, `url_sanitizer.dart`
  - `screens/` — `splash_screen.dart`, `home_screen.dart`, `settings_screen.dart`
  - `widgets/` — `brand_logo.dart`, `download_item_card.dart`, `format_selector.dart`, `video_preview_card.dart`, `spotlight_tutorial.dart`, `quick_access_permission_sheet.dart`
- **Kotlin (`android/app/src/main/kotlin/com/socialdownloader/app/`):**
  - `MainActivity.kt`, `YtdlpEngine.kt`, `DownloadService.kt`, `ShareReceiverActivity.kt`, `FloatingBubbleService.kt`, `AppSettingsStore.kt`, `DownloadHistoryStore.kt`, `TempMediaManager.kt`, `ThemeTokens.kt`, `UrlSanitizer.kt`
- **Recursos Android (`android/app/src/main/res/`):**
  - `mipmap-anydpi-v26/ic_launcher.xml`, `ic_launcher_round.xml` + `drawable(-night)/ic_launcher_background.xml`, `ic_launcher_foreground.xml`, `ic_launcher_monochrome.xml`
  - `drawable/ic_brand_logo_light.xml`, `ic_brand_logo_dark.xml`, `ic_brand_mark_light.xml`, `ic_brand_mark_dark.xml`
  - `drawable(-night)(-v21)/launch_background.xml`
- **Testes e CI:** `test/` (unitários/widget Dart) e `.github/workflows/build-android-apk.yml`
