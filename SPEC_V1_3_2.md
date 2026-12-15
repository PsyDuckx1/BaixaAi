# SPEC v1.3.2 — BaixaAi (Letreiro Estilizado "Traço Único")

Objetivo: Introduzir na atualização **v1.3.2** o letreiro vetorial estilizado oficial **BaixaAi — Traço Único** (Opção 1 aprovada), reproduzindo fielmente a geometria, proporções, degradê e variantes de tema para acompanhar a logo **B Traço Único**.

---

## Pacote 1 — Letreiro Vetorial Oficial (`BrandWordmark` — Traço Único)
**Contexto:** Atualmente (`v1.3`), o nome **BaixaAi** na `SplashScreen` e na `AppBar` da `HomeScreen` é renderizado com texto padrão (`Text('BaixaAi')`). Na **v1.3.2**, o nome passa a usar um wordmark vetorial exclusivo que compartilha o mesmo DNA geométrico da logo **B Traço Único**.

**Características visuais obrigatórias (reproduzir exatamente):**
- **ViewBox oficial do letreiro:** `0 0 360 88` (`aspectRatio = 360 / 88 ≈ 4.0909`).
- **Traço base uniforme:** `stroke-width: 9.2`, `stroke-linecap: round`, `stroke-linejoin: round` (barra horizontal do `A` com `stroke-width: 8.8`; chevron do `i` final com `stroke-width: 6.8`).
- **Identidade das letras:**
  - **`B`:** traço único contínuo com a haste inferior esquerda aberta (`M51 68 ... H37.5 V68`), espelhando diretamente o `B` do ícone oficial.
  - **`a`, `i`, `x`, `a`:** geometria monoline arredondada em `#181426` (Modo Claro) ou `#F4F2FA` (Midnight Purple), com pingo do primeiro `i` em `#7C5CFF` (Modo Claro) / `#8A6EFF` (Midnight Purple).
  - **`Ai`:**
    - **`A`:** vértice superior suavemente arredondado (`C276.5 22.8 279.5 22.8 281 26.5`) com gradiente diagonal `monoAi` (`x1="262" y1="20" x2="326" y2="70"`).
    - **`i` final:** haste no tom secundário (`#0D9488` / `#2EE6D6`) e **seta de download** no lugar do pingo (`M309.5 21.5 L318 29.5 L326.5 21.5`), ecoando a seta do ícone **B Traço Único**.
- **Variantes de cor aprovadas:**
  - **Modo Claro:**
    - `"Baixa"` (`B`, `a`, haste `i`, `x`, `a`): `#181426` (`tokens.textPrimary`)
    - Pingo do primeiro `i`: `#7C5CFF` (`tokens.logoGradientStart`)
    - Gradiente `monoAi` no `A`: `#7C5CFF` (`0%`) → `#5B3BE8` (`65%`) → `#0D9488` (`100%`)
    - Segundo `i` (haste + seta chevron): `#0D9488` (`tokens.logoGradientEnd`)
  - **Modo Escuro (Midnight Purple):**
    - `"Baixa"` (`B`, `a`, haste `i`, `x`, `a`): `#F4F2FA` (`tokens.textPrimary`)
    - Pingo do primeiro `i`: `#8A6EFF` (`tokens.logoGradientStart`)
    - Gradiente `monoAi` no `A`: `#8A6EFF` (`0%`) → `#7C5CFF` (`65%`) → `#2EE6D6` (`100%`)
    - Segundo `i` (haste + seta chevron): `#2EE6D6` (`tokens.logoGradientEnd`)

### SVG Oficial de Referência (copiar exatamente esta geometria para Flutter `CustomPainter`)

```xml
<!-- Letreiro BaixaAi — Modo Claro -->
<svg width="360" height="88" viewBox="0 0 360 88" fill="none" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <linearGradient id="monoAi" x1="262" y1="20" x2="326" y2="70" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#7C5CFF" />
      <stop offset="65%" stop-color="#5B3BE8" />
      <stop offset="100%" stop-color="#0D9488" />
    </linearGradient>
  </defs>
  <path d="M51 68 H63 C71 68 76.5 62.8 76.5 55.8 C76.5 48.8 71 43.8 63 43.8 H46 H60.5 C68 43.8 73.5 39 73.5 32.5 C73.5 26 68 21 60.5 21 H37.5 V68"
        stroke="#181426" stroke-width="9.2" stroke-linecap="round" stroke-linejoin="round" />
  <circle cx="107" cy="53.5" r="14.5" stroke="#181426" stroke-width="9.2" />
  <path d="M121.5 39 V68" stroke="#181426" stroke-width="9.2" stroke-linecap="round" />
  <path d="M141 40 V68" stroke="#181426" stroke-width="9.2" stroke-linecap="round" />
  <circle cx="141" cy="23" r="4.8" fill="#7C5CFF" />
  <path d="M162 40 L188 68 M188 40 L162 68" stroke="#181426" stroke-width="9.2" stroke-linecap="round" />
  <circle cx="222" cy="53.5" r="14.5" stroke="#181426" stroke-width="9.2" />
  <path d="M236.5 39 V68" stroke="#181426" stroke-width="9.2" stroke-linecap="round" />
  <path d="M259 68 L275 26.5 C276.5 22.8 279.5 22.8 281 26.5 L297 68"
        stroke="url(#monoAi)" stroke-width="9.2" stroke-linecap="round" stroke-linejoin="round" />
  <path d="M266.5 54.5 H289.5" stroke="url(#monoAi)" stroke-width="8.8" stroke-linecap="round" />
  <path d="M318 40 V68" stroke="#0D9488" stroke-width="9.2" stroke-linecap="round" />
  <path d="M309.5 21.5 L318 29.5 L326.5 21.5" stroke="#0D9488" stroke-width="6.8" stroke-linecap="round" stroke-linejoin="round" />
</svg>
```

```xml
<!-- Letreiro BaixaAi — Modo Escuro (Midnight Purple) -->
<svg width="360" height="88" viewBox="0 0 360 88" fill="none" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <linearGradient id="monoAi" x1="262" y1="20" x2="326" y2="70" gradientUnits="userSpaceOnUse">
      <stop offset="0%" stop-color="#8A6EFF" />
      <stop offset="65%" stop-color="#7C5CFF" />
      <stop offset="100%" stop-color="#2EE6D6" />
    </linearGradient>
  </defs>
  <path d="M51 68 H63 C71 68 76.5 62.8 76.5 55.8 C76.5 48.8 71 43.8 63 43.8 H46 H60.5 C68 43.8 73.5 39 73.5 32.5 C73.5 26 68 21 60.5 21 H37.5 V68"
        stroke="#F4F2FA" stroke-width="9.2" stroke-linecap="round" stroke-linejoin="round" />
  <circle cx="107" cy="53.5" r="14.5" stroke="#F4F2FA" stroke-width="9.2" />
  <path d="M121.5 39 V68" stroke="#F4F2FA" stroke-width="9.2" stroke-linecap="round" />
  <path d="M141 40 V68" stroke="#F4F2FA" stroke-width="9.2" stroke-linecap="round" />
  <circle cx="141" cy="23" r="4.8" fill="#8A6EFF" />
  <path d="M162 40 L188 68 M188 40 L162 68" stroke="#F4F2FA" stroke-width="9.2" stroke-linecap="round" />
  <circle cx="222" cy="53.5" r="14.5" stroke="#F4F2FA" stroke-width="9.2" />
  <path d="M236.5 39 V68" stroke="#F4F2FA" stroke-width="9.2" stroke-linecap="round" />
  <path d="M259 68 L275 26.5 C276.5 22.8 279.5 22.8 281 26.5 L297 68"
        stroke="url(#monoAi)" stroke-width="9.2" stroke-linecap="round" stroke-linejoin="round" />
  <path d="M266.5 54.5 H289.5" stroke="url(#monoAi)" stroke-width="8.8" stroke-linecap="round" />
  <path d="M318 40 V68" stroke="#2EE6D6" stroke-width="9.2" stroke-linecap="round" />
  <path d="M309.5 21.5 L318 29.5 L326.5 21.5" stroke="#2EE6D6" stroke-width="6.8" stroke-linecap="round" stroke-linejoin="round" />
</svg>
```

### Proporções dos Lockups (referência oficial)
- **Lockup vertical na `SplashScreen` (referência 1024×1024 aprovada):**
  - Proporção base (`BrandLogo` : espaçamento vertical : largura do `BrandWordmark`): `440 : 54 : 680` (`1 : 0.1227 : 1.5455`).
  - Com `BrandLogo(size: 88)`: espaçamento vertical `~11`–`12 dp` e `BrandWordmark` com largura `136 dp` (altura `~33.2 dp`, mantendo o aspect ratio `360 : 88`).
- **Lockup horizontal na `AppBar` da `HomeScreen` (topo esquerdo):**
  - Ao lado da `BrandLogo(size: 30)` + `SizedBox(width: 8)`–`10`, usar `BrandWordmark` compacto com altura `~20`–`22 dp` (largura `~82`–`90 dp`, respeitando o aspect ratio `360 : 88`).

### Escopo de Implementação Flutter (quando executar a v1.3.2)
- **`lib/widgets/brand_wordmark.dart` (novo):** widget `BrandWordmark` com `CustomPaint` reproduzindo exatamente o SVG `0 0 360 88` usando `AppTheme.tokensOf(context)` e `Semantics(label: 'BaixaAi')`.
- **`lib/screens/splash_screen.dart`:** substituir `Text('BaixaAi', ...)` pelo `BrandWordmark` mantendo a proporção do lockup vertical aprovado.
- **`lib/screens/home_screen.dart`:** substituir `Text('BaixaAi', ...)` no `AppBar` pelo `BrandWordmark` compacto ao lado de `BrandLogo(size: 30)`.
- **Testes (`test/`):** adicionar teste unitário/widget garantindo renderização do `BrandWordmark` nos temas Claro e Midnight Purple e ajustar eventuais `find.text('BaixaAi')` em `SplashScreen` / `HomeScreen` para `find.bySemanticsLabel('BaixaAi')` ou `find.byType(BrandWordmark)`.

**Critério de pronto (Pacote 1):** O letreiro **BaixaAi — Traço Único** exibido na `SplashScreen` e na `HomeScreen` (Modo Claro e Midnight Purple) reproduz fielmente as coordenadas, espessuras, gradiente e setinha no `i` da especificação acima.

---

## Pacote 2 — Letreiro Vetorial nos Overlays Nativos Android
**Contexto:** Além da UI Flutter, os dois overlays nativos exibem o cabeçalho visual da marca (logo + nome):
- `FloatingBubbleService.kt` (painel do Acesso Rápido): exibe `[BrandLogo 26dp] BaixaAi • Acesso Rápido`.
- `ShareReceiverActivity.kt` (mini overlay ao compartilhar): exibe `[BrandLogo 26dp] BaixaAi • $platform`.

**Escopo de Implementação Android (quando executar a v1.3.2):**
- **Drawables vetoriais (`android/app/src/main/res/drawable/`):**
  - Criar `ic_brand_wordmark_light.xml` e `ic_brand_wordmark_dark.xml` com `viewportWidth="360"`, `viewportHeight="88"`, reproduzindo exatamente os mesmos paths/espessuras do SVG oficial acima e usando `<aapt:attr name="android:strokeColor">` com `<gradient>` linear no `A` (mesmo padrão de `ic_brand_logo_light.xml` / `ic_brand_logo_dark.xml`).
- **`ThemeTokens.kt`:** adicionar `wordmarkDrawableRes: Int` em `NativeThemeTokens` apontando para `ic_brand_wordmark_light` (Modo Claro) e `ic_brand_wordmark_dark` (Midnight Purple).
- **`FloatingBubbleService.kt`:** no cabeçalho do painel expandido, exibir `[BrandLogo 26dp]` + `ImageView` com `tokens.wordmarkDrawableRes` (`~78×19 dp`, `contentDescription = "BaixaAi"`) + `TextView` secundário `"• Acesso Rápido"`.
- **`ShareReceiverActivity.kt`:** no cabeçalho do mini overlay, exibir `[BrandLogo 26dp]` + `ImageView` com `tokens.wordmarkDrawableRes` (`~78×19 dp`, `contentDescription = "BaixaAi"`) + badge com `$platform` ao lado.
- **Onde manter texto comum (não estilizar):** notificações do `DownloadService.kt`, textos explicativos/permissões (`settings_screen.dart`, `quick_access_permission_sheet.dart`), pastas de salvamento (`Downloads/BaixaAi`, `Movies/BaixaAi`), `AndroidManifest.xml` e labels de acessibilidade (`Semantics`).

**Critério de pronto (Pacote 2):** Todos os cabeçalhos visuais da marca no app (Splash, topo da `HomeScreen`, painel flutuante do Acesso Rápido e mini overlay de compartilhamento) exibem o letreiro estilizado **BaixaAi — Traço Único** de forma consistente nos dois temas.

---

## Pacote 3 — Respeitar Barra de Navegação e Botões de Ação do Android (Xiaomi / Edge-to-Edge)
**Problema observado:** Em aparelhos com barra de navegação por 3 botões (especialmente Xiaomi / HyperOS / MIUI com botões de Voltar, Início e Recentes/Widgets) e Edge-to-Edge do Android 15, elementos próximos à base da tela ficam parcial ou totalmente embaixo dos botões do sistema.

**Diagnóstico no código atual:**
- `HomeScreen` (`lib/screens/home_screen.dart:845`) e `SettingsScreen` (`lib/screens/settings_screen.dart:256`) usam `ListView` com padding inferior fixo (`24` e `28`) sem somar `MediaQuery.paddingOf(context).bottom` / `SafeArea`.
- `_QuickAccessPermissionSheet` (`lib/widgets/quick_access_permission_sheet.dart:28`) usa padding inferior fixo (`16`), embora `showModalBottomSheet(useSafeArea: true)` só proteja o topo por padrão.
- `SpotlightTutorialOverlay` (`lib/widgets/spotlight_tutorial.dart:163,169`) limita o tooltip com `size.height - 230` fixo sem considerar altura real + `padding.bottom`.
- `ShareReceiverActivity.kt:369` aplica margem inferior fixa `dp(28)` sem consultar `WindowInsetsCompat` da barra de navegação (`~48 dp` no modo 3 botões).

**Escopo para corrigir na v1.3.2:**
- **`lib/screens/home_screen.dart`:** somar `MediaQuery.paddingOf(context).bottom` ao padding inferior da `ListView` (`24 + bottomInset`) — ou envolver o conteúdo com `SafeArea(top: false)` — garantindo que os últimos cards fiquem acima dos botões do Android.
- **`lib/screens/settings_screen.dart`:** somar `MediaQuery.paddingOf(context).bottom` ao padding inferior da `ListView` (`28 + bottomInset`).
- **`lib/widgets/quick_access_permission_sheet.dart`:** envolver o card do bottom-sheet com `SafeArea(top: false)` (ou adicionar `MediaQuery.paddingOf(context).bottom` ao padding inferior) para que os botões *"Agora não"* e *"Permitir"* nunca fiquem atrás da barra de navegação.
- **`lib/widgets/spotlight_tutorial.dart`:** garantir que o card explicativo respeite `padding.top` e `padding.bottom` (incluindo proteção contra overflow/sobreposição com os botões do sistema em telas menores ou fontes grandes).
- **`android/app/src/main/kotlin/com/socialdownloader/app/ShareReceiverActivity.kt`:** aplicar `ViewCompat.setOnApplyWindowInsetsListener` no `root` usando `WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout()`, somando `insets.bottom` à margem inferior do card (`dp(28) + insets.bottom`) e respeitando também `insets.left`, `insets.right` e `insets.top`.
- **`android/app/src/main/kotlin/com/socialdownloader/app/FloatingBubbleService.kt`:** garantir que o painel flutuante e os limites de arraste da bolha considerem a área segura da barra de navegação e da status bar.

**Critério de pronto (Pacote 3):** Em aparelhos Xiaomi (MIUI/HyperOS) e Android com barra de 3 botões ou gestos, nenhum card, botão ou overlay inferior fica sob os botões de Voltar, Início ou Recentes/Widgets.

---

## Pacote 4 — Corrigir Desalinhamento do Tutorial Inicial com Permissão de Notificações
**Problema observado:** No primeiro início do app, o diálogo de permissão de notificações do Android aparece junto com o tutorial inicial (`SpotlightTutorialOverlay`). Ao permitir as notificações e voltar para o app, a tela se acomoda para baixo enquanto o recorte de destaque do **passo 1** (*"Só para enviar"*) fica travado no lugar antigo, destacando o vazio — voltando ao normal apenas ao clicar em *"Próximo"*.

**Diagnóstico no código atual:**
- `MainActivity.kt:31` chama `requestNotificationPermissionIfNeeded()` diretamente no `onCreate()`, abrindo o diálogo do sistema antes mesmo de o Flutter concluir a `SplashScreen`, `_loadInitialData()` e `_checkClipboardSuggestion()`.
- `SpotlightTutorialOverlay` (`lib/widgets/spotlight_tutorial.dart:45-48`) mede `_targetRect` **uma única vez** no `initState()` via `addPostFrameCallback`, sem observar mudanças de ciclo de vida (`resumed`), métricas de janela (`didChangeMetrics` / insets após fechar diálogo) ou deslocamentos causados pelo banner assíncrono `_clipboardSuggestion` no topo da `ListView`.

**Escopo para corrigir na v1.3.2:**
- **Separar o diálogo de notificações do início do tutorial (`MainActivity.kt` + `HomeScreen`):**
  - Remover `requestNotificationPermissionIfNeeded()` de `MainActivity.onCreate()`.
  - Expor método `requestNotificationPermission` no `MethodChannel` aguardando `onRequestPermissionsResult` na `MainActivity`.
  - Na `HomeScreen`, solicitar a permissão de notificações **após** o usuário concluir/pular o tutorial inicial (ou antes de montar o `SpotlightTutorialOverlay`, aguardando o resultado da permissão e o próximo frame estável), evitando disputa de foco e mudança de insets durante o passo 1.
- **Tornar o `SpotlightTutorialOverlay` resiliente a qualquer mudança de layout (`lib/widgets/spotlight_tutorial.dart`):**
  - Adicionar `WidgetsBindingObserver` em `_SpotlightTutorialOverlayState` para re-medir `_targetRect` em `didChangeMetrics()` e `didChangeAppLifecycleState(AppLifecycleState.resumed)`.
  - Re-medir também após rebuilds (`didUpdateWidget` / frame callback quando a posição do `targetKey` divergir da atual) e garantir visibilidade do alvo (`Scrollable.ensureVisible` se necessário) antes de calcular o recorte.
  - Durante o tutorial ativo (`_showTutorial == true`), evitar inserções assíncronas acima do alvo (como o banner `_clipboardSuggestion` entrando depois da medição inicial) sem re-medir imediatamente o destaque.

**Critério de pronto (Pacote 4):** Na primeira abertura do app (instalação limpa), tanto durante quanto após o diálogo de permissão de notificações, o **passo 1** do tutorial destaca com precisão o chip *"Só para enviar"* sem deslocar para o vazio.
