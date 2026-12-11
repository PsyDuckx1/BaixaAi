# BaixaAi

Baixador de vídeos e áudios de redes sociais (X/Twitter, Instagram, TikTok, Reddit, YouTube, etc.) rápido, sem anúncios e **100% local no Android**, usando `yt-dlp` + `ffmpeg` embutidos no APK (`youtubedl-android`).

> **Para agentes de IA:** leia primeiro [AGENTS.md](./AGENTS.md) e o arquivo `SPEC` da versão atual ([SPEC_V1_0.md](./SPEC_V1_0.md)).

## Recursos (`v1.0.0`)
- **Motor 100% local:** `youtubedl-android` (`yt-dlp` + `ffmpeg`) executado nativamente via Kotlin `MethodChannel` e `EventChannel` (zero servidor externo).
- **Compartilhar sem sair do app (padrão):** ao selecionar o **BaixaAi** no menu *Compartilhar* de qualquer rede social, uma mini janela transparente (`ShareReceiverActivity`) aparece sobre o app atual, inicia o download em segundo plano e fecha automaticamente.
- **Limpeza automática de URLs:** remove parâmetros de rastreio (`?s=`, `igsh=`, `si=`, etc.) antes de iniciar o download.
- **Bolinha flutuante persistente (opcional):** ativável nas configurações do app para manter um atalho flutuante na tela e baixar links copiados rapidamente.
- **Tema escuro por padrão:** interface em Material 3 com seletor de formato/qualidade (MP4 1080p, 720p, 480p ou áudio MP3) e histórico persistido localmente.

## Como usar
1. **Pelo menu Compartilhar (recomendado):** em qualquer rede social, toque em **Compartilhar** → **BaixaAi**. O download começa em segundo plano sem tirar você do app.
2. **Pelo app:** abra o **BaixaAi**, cole o link (ou use o botão de colar da área de transferência), escolha o formato desejado e toque em baixar.
3. **Pela bolinha flutuante (opcional):** ative a opção nas configurações do app, conceda a permissão de sobreposição e toque na bolinha quando quiser colar e baixar um link rapidamente.

Os arquivos baixados são salvos no armazenamento público do aparelho (`Downloads/BaixaAi` ou `Movies/BaixaAi`, conforme configuração).

## Permissões Android
- `INTERNET`: necessária para baixar mídias via `yt-dlp`.
- `POST_NOTIFICATIONS`: exibe o progresso e a conclusão dos downloads em segundo plano (Android 13+).
- `FOREGROUND_SERVICE` / `FOREGROUND_SERVICE_DATA_SYNC`: mantém downloads e a bolinha flutuante ativos em segundo plano sem interrupção pelo sistema.
- `SYSTEM_ALERT_WINDOW`: opcional, usada apenas se você ativar a **Bolinha flutuante** nas configurações.
- `WRITE_EXTERNAL_STORAGE` (apenas Android 9 / API ≤ 28): gravação de arquivos no armazenamento compartilhado em versões antigas do Android.

## Como baixar o APK pelo GitHub Actions
O build do APK Android (`arm64`) é automatizado pelo workflow [`.github/workflows/build-android-apk.yml`](./.github/workflows/build-android-apk.yml) a cada `push` na branch `main` (exceto alterações apenas em `.md`) ou manualmente via `workflow_dispatch`:

1. Acesse a aba **Actions** do repositório no GitHub.
2. Selecione o workflow **Build Android APK** e abra a execução mais recente (ou clique em **Run workflow** para disparar um novo build).
3. Na seção **Artifacts** no final da página da execução, baixe **`SocialDownloader.apk`**.
4. Extraia o arquivo `.zip` baixado pelo GitHub e instale o `SocialDownloader.apk` no seu dispositivo Android (habilitando a instalação de fontes desconhecidas, se solicitado).

## Desenvolvimento e Validação
```bash
flutter pub get
flutter analyze
flutter test
```

Para gerar o APK localmente:
```bash
flutter build apk --release --target-platform android-arm64
```
