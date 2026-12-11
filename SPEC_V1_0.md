# SPEC v1.0 — BaixaAi (Android Local APK)

Objetivo: App Android bonito, rápido e sem anúncios para baixar vídeos e áudios de redes sociais 100% localmente usando `yt-dlp` + `ffmpeg` embutidos no APK.

---

## Pacote 1 — Base Flutter, UI Principal & Limpeza de URL
**Escopo:**
- Inicializar o projeto Flutter para Android (`com.socialdownloader.app`) caso `pubspec.yaml` ainda não exista, mantendo a estrutura definida em `AGENTS.md`.
- Criar modelos em `lib/models/`:
  - `DownloadItem` (id, url, title, platform, format `mp4`/`audio`, status `queued`/`downloading`/`completed`/`failed`, progress `0.0..1.0`, filePath, createdAt, errorMessage).
  - `AppSettings` (floatingBubbleEnabled `bool`, defaultFormat `mp4`/`audio`, autoDownloadOnShare `bool`).
- Criar `lib/services/url_sanitizer.dart`:
  - Extrair URL válida mesmo quando o app recebe texto junto (ex.: tweet + link).
  - Identificar plataforma (X/Twitter, Instagram, TikTok, Reddit, YouTube, Outro).
  - Remover query params de rastreio (`s`, `t`, `igsh`, `utm_*`, `fbclid`, etc.) preservando params essenciais (ex.: `v=` no YouTube).
- Criar `lib/services/storage_service.dart` (usando `shared_preferences`) para salvar histórico de downloads e `AppSettings`.
- Criar UI em Material 3 Dark (`lib/screens/home_screen.dart` + widgets):
  - Campo de URL com botão **Colar** e chips de formato (**Vídeo MP4** / **Só Áudio**).
  - Botão **Baixar** + lista de downloads recentes (com progresso, abrir arquivo e recompartilhar).
  - Toggle visível (ou ícone de ajustes) para **"Bolinha flutuante sempre ativa"**.
- Criar testes unitários em `test/url_sanitizer_test.dart` cobrindo X, Instagram, TikTok, YouTube e texto misto.

**Critério de pronto:** `flutter analyze` e `flutter test` passando sem erros.

---

## Pacote 2 — Motor Nativo Android (`youtubedl-android` + `MethodChannel`)
**Escopo:**
- Configurar `android/app/build.gradle` (ou `.kts`) com as dependências `youtubedl-android` (`library` + `ffmpeg`) e `abiFilters` para `arm64-v8a` (e `minSdk >= 24`).
- Configurar `AndroidManifest.xml` com permissões necessárias (`INTERNET`, `POST_NOTIFICATIONS`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_DATA_SYNC`) e `queries` se necessário.
- Implementar em Kotlin:
  - `YtdlpEngine.kt`: inicialização única do `YoutubeDL` + `FFmpeg`, método para atualizar `yt-dlp` (`updateYoutubeDL`), e execução de download com callback de progresso.
  - `DownloadService.kt`: Foreground Service com notificação de progresso em tempo real e notificação de conclusão (abrindo o vídeo ao tocar).
  - Salvar arquivos finais na pasta pública `Downloads/SocialDownloader` (usando `MediaStore` no Android 10+ para aparecer direto na Galeria/Arquivos).
  - Conectar `MethodChannel` (`com.socialdownloader/ytdlp`) e `EventChannel` (`com.socialdownloader/ytdlp_progress`) no `MainActivity.kt`.
- Conectar `lib/services/downloader_service.dart` ao canal nativo (mantendo interface testável para testes Dart).

**Critério de pronto:** `flutter analyze` e `flutter test` passando; ponte Kotlin compilável no Gradle.

---

## Pacote 3 — Compartilhar sem Sair do App (Comportamento Padrão)
**Escopo:**
- Criar `ShareReceiverActivity.kt` registrada no `AndroidManifest.xml` com:
  - `intent-filter` para `android.intent.action.SEND` (`text/plain`).
  - Tema translúcido/dialog (`Theme.Translucent.NoTitleBar` ou `Theme.Material3.Dark.Dialog`) para aparecer **por cima** da rede social sem abrir a tela principal do app.
- Fluxo ao compartilhar de qualquer rede social:
  1. Extrai e sanitiza a URL recebida.
  2. Exibe uma mini janela/bolinha flutuante rápida por cima do app atual com opção **Baixar MP4** / **Só Áudio** (ou inicia direto se `autoDownloadOnShare` estiver ativo).
  3. Dispara o `DownloadService` em segundo plano e **fecha a `ShareReceiverActivity` imediatamente** (`finish()`), mantendo o usuário na rede social enquanto o download termina na barra de notificações.

**Critério de pronto:** `flutter analyze` e `flutter test` passando; `ShareReceiverActivity` declarada e integrada ao `DownloadService`.

---

## Pacote 4 — Bolinha Flutuante Persistente (Opcional)
**Escopo:**
- Adicionar permissão `SYSTEM_ALERT_WINDOW` no `AndroidManifest.xml`.
- Implementar `FloatingBubbleService.kt` (Foreground Service):
  - Só é iniciado quando o usuário ativa o toggle **"Bolinha flutuante sempre ativa"** no app.
  - Se a permissão *"Sobrepor a outros apps"* não estiver concedida, abrir a tela de configurações do Android (`ACTION_MANAGE_OVERLAY_PERMISSION`) guiando o usuário.
  - Renderizar uma bolinha discreta e arrastável na borda da tela.
  - Ao tocar na bolinha: abre um mini card em foco sobre o app atual com botão **Colar e Baixar** (`MP4` / `Áudio`), dispara o `DownloadService` em background e recolhe de volta para a bolinha.
- Conectar o toggle da UI Flutter ao `MethodChannel` (`startFloatingBubble` / `stopFloatingBubble` / `hasOverlayPermission`).

**Critério de pronto:** `flutter analyze` e `flutter test` passando; serviço opcional funcional sem afetar o modo padrão.

---

## Pacote 5 — GitHub Actions (APK) & Polimento Final
**Escopo:**
- Criar `.github/workflows/build-android-apk.yml`:
  - Triggers: `workflow_dispatch` e `push` na `main` com `paths-ignore: ['**.md']`.
  - Passos: `actions/checkout@v4`, `actions/setup-java@v4` (Java 17), `subosito/flutter-action@v2`, `flutter pub get`, `flutter analyze`, `flutter test`, `flutter build apk --release --target-platform android-arm64`.
  - Upload do artifact `SocialDownloader.apk`.
- Revisar `README.md` com instruções de uso, permissões e como baixar o APK pelo GitHub Actions.
- Rodar `flutter analyze` e `flutter test` finais.

**Critério de pronto:** Workflow válido, análise estática e testes 100% verdes.
