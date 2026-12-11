# BaixaAi

Baixador de vídeos de redes sociais (X/Twitter, Instagram, TikTok, Reddit, YouTube, etc.) rápido, sem anúncios e **100% local no Android** usando `yt-dlp` + `ffmpeg` embutidos no APK.

> **Para agentes de IA:** leia primeiro [AGENTS.md](./AGENTS.md) e o arquivo `SPEC` da versão atual ([SPEC_V1_0.md](./SPEC_V1_0.md)).

## Versão Atual (`v1.0.0` — Planejamento)
- **Motor local:** `youtubedl-android` (`yt-dlp` + `ffmpeg`) via Kotlin `MethodChannel` (zero servidor).
- **Compartilhar sem sair do app (padrão):** selecionar o app no menu *Compartilhar* abre uma mini janela transparente por cima da rede social, inicia o download e fecha sozinho.
- **Bolinha flutuante (opcional):** toggle no app para manter uma bolinha flutuante na tela o tempo todo e colar links rapidamente.

## Validação
```bash
flutter analyze
flutter test
```

## Build do APK
Workflow automatizado em `.github/workflows/build-android-apk.yml` (GitHub Actions).
