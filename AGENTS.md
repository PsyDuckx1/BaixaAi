# BaixaAi — Guia Rápido do Projeto

Stack: Flutter (Dart) + Android nativo (Kotlin) com `youtubedl-android` (`yt-dlp` + `ffmpeg` embutidos no APK).

## Regras para Economizar Tokens (Obrigatório)
1. Leia este arquivo e apenas o Pacote alvo de `SPEC_V1_0.md` antes de explorar o código.
2. Arquivos > 400 linhas: NUNCA leia inteiro. Use `rg -n` e leia apenas a faixa de linhas necessária (100–150 linhas).
3. Padrões obrigatórios do projeto:
   - UI em Material 3 com tema escuro por padrão.
   - Motor de download 100% local no Android via `MethodChannel` (`com.socialdownloader/ytdlp`) e `EventChannel` (`com.socialdownloader/ytdlp_progress`).
   - Comportamento padrão ao compartilhar: `ACTION_SEND` abre mini overlay transparente (`ShareReceiverActivity`) sobre o app atual, dispara o download em background e fecha automaticamente sem tirar o usuário da rede social.
   - Bolinha flutuante persistente (`SYSTEM_ALERT_WINDOW` + Foreground Service) é **opcional** (controlada por toggle nas configurações do app).
   - Sempre limpar parâmetros de rastreio das URLs (`?s=`, `igsh=`, etc.) antes de passar ao `yt-dlp`.
4. Sempre valide antes de concluir (quando o projeto Flutter estiver inicializado):
   - `flutter analyze`
   - `flutter test`

## Mapa de Pastas e Arquivos
- `lib/models/` — modelos (`DownloadItem`, `MediaFormat`, `AppSettings`)
- `lib/services/` — `url_sanitizer.dart`, `downloader_service.dart`, `storage_service.dart`
- `lib/screens/` — `home_screen.dart`, `settings_screen.dart`
- `lib/widgets/` — cards de download, seletor de formato, barra de progresso
- `android/app/src/main/kotlin/` — `MainActivity.kt`, `YtdlpEngine.kt`, `DownloadService.kt`, `ShareReceiverActivity.kt`, `FloatingBubbleService.kt`
- `test/` — testes unitários Dart
- `.github/workflows/` — `build-android-apk.yml`
