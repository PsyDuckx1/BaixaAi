# SPEC v1.3 — BaixaAi (Correções & Ajustes Pós-v1.2)

Objetivo: Corrigir a fidelidade da logo oficial **B Traço Único** e remover o texto/descrição automática ao compartilhar vídeos pelo **Acesso Rápido** e pelo app.

---

## Pacote 1 — Correção da Logo Oficial ("B Traço Único")
**Problema observado na v1.2:** A logo aplicada nos ícones e widgets da v1.2 divergiu do desenho aprovado pelo usuário (**3. B Traço Único** do protótipo visual).

**Escopo para corrigir na v1.3:**
- Reproduzir fielmente a geometria exata do SVG aprovado (**viewBox `0 0 48 48`**):
  - **Traço contínuo do "B":** `M23 35H28C31.8 35 34.5 32.5 34.5 29C34.5 25.5 31.8 23 28 23H20.5H27C30.5 23 33 20.6 33 17.5C33 14.4 30.5 12 27 12H16V35` (`stroke-width: 4`, `linecap: round`, `linejoin: round`).
  - **Ponta da seta na haste esquerda:** `M11.5 30.5L16 35L20.5 30.5` (`stroke-width: 4`, `linecap: round`, `linejoin: round`).
- **Variantes de cor aprovadas:**
  - **Modo Claro:** fundo `#EFEAFF`, gradiente `#7C5CFF → #5B3BE8 → #0D9488`, ponta da seta em `#0D9488`.
  - **Modo Escuro (Midnight Purple):** fundo `#1A132B`, gradiente `#8A6EFF → #7C5CFF → #2EE6D6`, ponta da seta em `#2EE6D6`.
- **SVG Oficial de Referência (copiar exatamente esta geometria para Flutter `CustomPainter` e `VectorDrawable` Android):**

```xml
<!-- Modo Claro -->
<svg width="48" height="48" viewBox="0 0 48 48" fill="none" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <linearGradient id="bc3_l" x1="34" y1="12" x2="14" y2="36" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#7C5CFF"/>
      <stop offset="70%" stop-color="#5B3BE8"/>
      <stop offset="100%" stop-color="#0D9488"/>
    </linearGradient>
  </defs>
  <rect width="48" height="48" rx="14" fill="#EFEAFF"/>
  <path d="M23 35H28C31.8 35 34.5 32.5 34.5 29C34.5 25.5 31.8 23 28 23H20.5H27C30.5 23 33 20.6 33 17.5C33 14.4 30.5 12 27 12H16V35" stroke="url(#bc3_l)" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M11.5 30.5L16 35L20.5 30.5" stroke="#0D9488" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
```

```xml
<!-- Modo Escuro (Midnight Purple) -->
<svg width="48" height="48" viewBox="0 0 48 48" fill="none" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <linearGradient id="bc3_d" x1="34" y1="12" x2="14" y2="36" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#8A6EFF"/>
      <stop offset="70%" stop-color="#7C5CFF"/>
      <stop offset="100%" stop-color="#2EE6D6"/>
    </linearGradient>
  </defs>
  <rect width="48" height="48" rx="14" fill="#1A132B"/>
  <path d="M23 35H28C31.8 35 34.5 32.5 34.5 29C34.5 25.5 31.8 23 28 23H20.5H27C30.5 23 33 20.6 33 17.5C33 14.4 30.5 12 27 12H16V35" stroke="url(#bc3_d)" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M11.5 30.5L16 35L20.5 30.5" stroke="#2EE6D6" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
```
- Atualizar todos os pontos onde a logo aparece:
  - `lib/widgets/brand_logo.dart` (usado na `HomeScreen` e `SplashScreen`).
  - Drawables vetoriais Android (`ic_brand_logo_light.xml`, `ic_brand_logo_dark.xml`, `ic_brand_mark_light.xml`, `ic_brand_mark_dark.xml`).
  - Adaptive Icon (`ic_launcher_foreground.xml`, `ic_launcher_monochrome.xml`, `ic_launcher_background.xml`) e `launch_background.xml`.

**Critério de pronto:** Logo exibida no launcher, Splash, `HomeScreen` e `FloatingBubbleService` idêntica à **3. B Traço Único** aprovada.

---

## Pacote 2 — Compartilhar Apenas o Vídeo (Sem Descrição Automática)
**Problema observado na v1.2:** Ao baixar no modo **"Só para enviar"** (especialmente pelo **Acesso Rápido**) e tocar para compartilhar no WhatsApp, o app está enviando uma mensagem automática com a descrição/título do vídeo junto do arquivo.

**Escopo para corrigir na v1.3:**
- Garantir que o compartilhamento de mídia (tanto no **Acesso Rápido** / `FloatingBubbleService.kt`, quanto na notificação do `DownloadService.kt` e na `HomeScreen` via `share_plus`) envie **somente o arquivo de vídeo/áudio**:
  - **Kotlin (`Intent.ACTION_SEND`):** passar apenas `Intent.EXTRA_STREAM` (com a `content://` URI do `FileProvider` e `FLAG_GRANT_READ_URI_PERMISSION`); **remover** `Intent.EXTRA_TEXT` e `Intent.EXTRA_SUBJECT` ao compartilhar arquivos baixados.
  - **Flutter (`HomeScreen` / `DownloadItemCard`):** chamar `Share.shareXFiles([XFile(filePath)])` **sem** o parâmetro `text:` / `subject:`.
- Verificar compartilhamento direto para WhatsApp (vídeos de Instagram, X/Twitter, TikTok, etc.) garantindo que a tela de envio abra apenas com o vídeo pronto para enviar, sem legenda preenchida automaticamente.

**Critério de pronto:** Ao compartilhar qualquer vídeo baixado no modo *"Só para enviar"* para o WhatsApp, apenas o arquivo de vídeo é anexado, sem texto ou descrição automática.
