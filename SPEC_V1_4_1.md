# SPEC v1.4.1 — BaixaAi (Rodapé de Versão, Barra de Navegação Dark/Xiaomi e Fix do "X" da Bolinha)

Objetivo geral: Entregar uma atualização focada de polimento e estabilidade pós-`v1.4.0` (`1.4.1+6`), trazendo:
1. **Versão instalada no rodapé do app** (identificação imediata da versão em uso + atalho para checar atualizações).
2. **Correção da barra de navegação no Android/Xiaomi (MIUI/HyperOS)** para não ficar branca no tema escuro **Midnight Purple** (`#0D0A14`).
3. **Correção definitiva do "X" da bolinha flutuante (`FloatingBubbleService`)** para evitar que o `X` ou a bolinha fiquem presos na tela e alinhar o alvo de descarte com feedback tátil/magnético.

---

## Progresso dos Pacotes (para retomar em outra máquina)

- [x] **Pacote 1** — Rodapé com Versão Instalada e Atalho de Atualização *(implementado nesta branch, aguardando Pacotes 2 e 3)*
- [x] **Pacote 2** — Barra de Navegação Dark/Light e Edge-to-Edge no Android/Xiaomi
- [x] **Pacote 3** — Correção e Polimento do "X" de Fechar da Bolinha Flutuante
- [x] **Lançamento `v1.4.1+6`** — Atualizar `pubspec.yaml`, `docs/index.html`, validar, fazer merge na `main` e `git push origin main`

> **Onde retomar:** esta branch (`feat/v1.4.1`) já contém o Pacote 1. Ao terminar os Pacotes 2 e 3 aqui, fazer merge na `main` só no lançamento final (para não disparar o workflow `.github/workflows/build-android-apk.yml` com build incompleto sobre a `v1.4.0`).

---

## Regras de Leitura Econômica (AGENTS.md)

> Arquivos grandes (> 400 linhas) **nunca devem ser lidos inteiros** — usar `rg -n` / `grep -n` e ler apenas `100–150` linhas do trecho alvo:
> - `lib/screens/home_screen.dart`
> - `lib/screens/settings_screen.dart`
> - `android/app/src/main/kotlin/com/socialdownloader/app/FloatingBubbleService.kt`

---

## Pacote 1 — Rodapé com Versão Instalada e Atalho de Atualização (Dart UI + Testes)

**Arquivos alvo (4 arquivos):**
1. `lib/screens/home_screen.dart` *(ler apenas `initState`, `_loadInitialData`, `_silentlyCheckForAppUpdate` e o final do `ListView` no `build`)*
2. `lib/screens/settings_screen.dart` *(ler apenas `_loadAppUpdateInfo`, `_formatInstalledVersionLabel`, `_checkForAppUpdatesNow` e a seção `'Atualizações do App'` no `build`)*
3. `test/app_update_ui_test.dart`
4. `test/edge_to_edge_insets_test.dart`

**Escopo:**
- **`lib/screens/home_screen.dart`:**
  - Carregar a versão instalada no início via `_updateService.getInstalledVersion()` (armazenando em estado, ex.: `InstalledAppVersion? _installedVersion`).
  - Formatar dinamicamente sem hardcode:
    - Se `versionName` for válido e não for fallback vazio/`0.0.0` (com `versionCode <= 0`), exibir `BaixaAi v<versão>` (ex.: `BaixaAi v1.4.1`); caso contrário (ex.: ambiente de teste sem canal nativo), exibir apenas `BaixaAi`.
  - Adicionar um rodapé discreto e centralizado ao final do `ListView` da `HomeScreen` (após a lista de histórico / card vazio, respeitando `tokens.textSecondary` e o `bottomInset` já aplicado no `padding` do `ListView`).
  - Ao tocar no rodapé da Home, executar checagem manual de atualização (`_updateService.checkForUpdate(force: true)` com loading discreto no rodapé):
    - Se `hasUpdate == true`: abrir `showAppUpdateSheet(..., allowIgnore: false)`.
    - Se `hasUpdate == false`: exibir `SnackBar` *"Você já está na versão mais recente (vX.Y.Z)."*.
    - Em erro de rede: exibir `SnackBar` amigável *"Não foi possível verificar atualizações agora. Verifique sua conexão."*
- **`lib/screens/settings_screen.dart`:**
  - Garantir que `_formatInstalledVersionLabel()` trate o fallback `0.0.0` com `versionCode <= 0` exibindo `BaixaAi` (sem mostrar `v0.0.0` falso em testes sem canal nativo) e que a seção **"Atualizações do App"** permaneça clara e fácil de localizar (incluindo versão atual, última verificação e botão **"Verificar atualizações"**), com um rodapé discreto consistente ao final da tela caso faça sentido visual sem duplicar ruído.
- **`test/app_update_ui_test.dart` e `test/edge_to_edge_insets_test.dart`:**
  - Adicionar testes cobrindo:
    - Exibição da versão instalada no rodapé da `HomeScreen` (ex.: `BaixaAi v1.4.1`) quando `AppUpdateService` retorna versão válida.
    - Toque no rodapé da `HomeScreen` disparando checagem manual (cenário atualizado com `SnackBar` e cenário com nova versão abrindo `AppUpdateSheet`).
    - Manutenção do padding inferior (`padding.bottom`) no `ListView` da `HomeScreen` com o rodapé presente.

**Critério de pronto:** `flutter analyze` e `flutter test` passando 100%, respeitando Modo Claro (`#F6F6FA`) e Midnight Purple (`#0D0A14`).

---

## Pacote 2 — Barra de Navegação Dark/Light e Edge-to-Edge no Android/Xiaomi

**Arquivos alvo (5 arquivos):**
1. `lib/theme/app_theme.dart`
2. `lib/main.dart`
3. `android/app/src/main/kotlin/com/socialdownloader/app/MainActivity.kt`
4. `android/app/src/main/res/values/styles.xml`
5. `android/app/src/main/res/values-night/styles.xml`

**Escopo:**
- **`lib/theme/app_theme.dart`:**
  - Criar helper central `AppTheme.systemUiOverlayStyleFor(Brightness brightness)` retornando `SystemUiOverlayStyle`:
    - `statusBarColor: Colors.transparent`
    - `statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark`
    - `statusBarBrightness: isDark ? Brightness.dark : Brightness.light`
    - `systemNavigationBarColor: isDark ? AppThemeTokens.dark.background : AppThemeTokens.light.background` (`#0D0A14` no Midnight Purple e `#F6F6FA` no Modo Claro, evitando scrim branco da MIUI/HyperOS tanto na barra por gestos quanto na barra de 3 botões)
    - `systemNavigationBarDividerColor: Colors.transparent`
    - `systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark`
    - `systemNavigationBarContrastEnforced: false`
  - Configurar `appBarTheme.systemOverlayStyle` usando `AppTheme.systemUiOverlayStyleFor(brightness)` para que telas navegadas (`SettingsScreen`, etc.) mantenham os mesmos estilos de barra.
- **`lib/main.dart`:**
  - Chamar `await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);` no `main()` após `WidgetsFlutterBinding.ensureInitialized()`.
  - No `MaterialApp` (`builder:`), envolver o `child` em `AnnotatedRegion<SystemUiOverlayStyle>` usando `AppTheme.systemUiOverlayStyleFor(Theme.of(context).brightness)` para refletir imediatamente mudanças de tema (inclusive quando o usuário alterna entre Claro, Midnight Purple e Sistema nas Configurações).
- **`android/app/src/main/kotlin/com/socialdownloader/app/MainActivity.kt`:**
  - Criar helper `applySystemBarTheme(tokens: NativeThemeTokens)` chamado em `onCreate` e `onResume`:
    - `WindowCompat.setDecorFitsSystemWindows(window, false)`
    - `window.statusBarColor = Color.TRANSPARENT`
    - `window.navigationBarColor = tokens.background`
    - Em API 29+ (`Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q`): `window.isNavigationBarContrastEnforced = false` e `window.isStatusBarContrastEnforced = false`
    - `WindowInsetsControllerCompat(window, window.decorView)` definindo `isAppearanceLightStatusBars = !tokens.isDark` e `isAppearanceLightNavigationBars = !tokens.isDark`.
- **`android/app/src/main/res/values/styles.xml` e `values-night/styles.xml`:**
  - Adicionar `xmlns:tools="http://schemas.android.com/tools"` e configurar em `LaunchTheme` e `NormalTheme`:
    - `values/styles.xml` (claro): `android:statusBarColor` = `@android:color/transparent`, `android:navigationBarColor` = `#F6F6FA`, `android:windowLightStatusBar` (`tools:targetApi="m"`) = `true`, `android:windowLightNavigationBar` (`tools:targetApi="o_mr1"`) = `true`, `android:enforceNavigationBarContrast` (`tools:targetApi="q"`) = `false`.
    - `values-night/styles.xml` (escuro): `android:statusBarColor` = `@android:color/transparent`, `android:navigationBarColor` = `#0D0A14`, `android:windowLightStatusBar` (`tools:targetApi="m"`) = `false`, `android:windowLightNavigationBar` (`tools:targetApi="o_mr1"`) = `false`, `android:enforceNavigationBarContrast` (`tools:targetApi="q"`) = `false`.

**Critério de pronto:** `flutter analyze` e `flutter test` passando 100%, sem scrim/barra branca no tema Midnight Purple ou no Modo Claro, e sem regressão visual na transição Splash → Home → Configurações.

---

## Pacote 3 — Correção e Polimento do "X" de Fechar da Bolinha Flutuante (Android Nativo)

**Arquivos alvo (1 arquivo):**
1. `android/app/src/main/kotlin/com/socialdownloader/app/FloatingBubbleService.kt` *(ler apenas `onStartCommand`, `onDestroy`, `showBubble`, `touchListener` em `createBubbleView`, `showDismissZone`, `updateDismissZoneHoverState`, `hideDismissZone`, `dismissServiceFromDropZone` e `removeViewSafely`)*

**Escopo:**
- **Remoção garantida de views (fim do bug da bolinha/`X` travados na tela):**
  - Adicionar flag `@Volatile private var isStopping = false`.
  - Corrigir `removeViewSafely(view)`: **não** condicionar a remoção a `view.isAttachedToWindow` (se o usuário soltar rápido antes do attach completar, isso deixava o `X` órfão na tela). Esconder a view (`visibility = View.GONE`) e tentar `windowManager.removeViewImmediate(view)` com fallback `windowManager.removeView(view)` dentro de `runCatching`.
  - Em `dismissServiceFromDropZone()`: marcar `isStopping = true`, limpar `mainHandler.removeCallbacksAndMessages(null)`, atualizar `AppSettingsStore.updateFloatingBubbleEnabled(applicationContext, false)`, chamar `hideDismissZone()`, remover imediatamente `bubbleContainer` e `cardView` e zerar todas as referências antes de `stopForegroundCompat()` + `stopSelf()`.
  - Em `showBubble()`: abortar se `isStopping` ou `!AppSettingsStore.read(this).floatingBubbleEnabled`.
  - Em `onStartCommand()`: quando `intent?.action != ACTION_STOP`, verificar se `AppSettingsStore.read(this).floatingBubbleEnabled` ainda é `true` (se `false`, ex.: restart de `START_STICKY` após descarte, chamar `stopForegroundCompat()`, `stopSelf()` e retornar `START_NOT_STICKY`).
  - No `touchListener` do `createBubbleView()`: em `ACTION_UP` e `ACTION_CANCEL`, sempre resetar `dragging = false` e chamar `hideDismissZone()`, garantindo que nunca fique estado de arrasto pendente.
- **Alinhamento preciso e comportamento estilo sistema no `X`:**
  - Em `showDismissZone()`: em API 30+, definir `params.fitInsetsTypes = 0` para que `params.y = dp(DISMISS_BOTTOM_MARGIN_DP) + bounds.insetBottom` não seja somado em dobro pelo `WindowManager`.
  - Em `updateDismissZoneHoverState()`: calcular o centro real na tela da bolinha (`bubbleCircleView`) e do círculo do `X` (`dismissCircleView`) usando `getLocationOnScreen` (quando anexados, com fallback matemático), eliminando erro de offset quando o pill `"Pronto • Tocar"` está visível ou em telas com barra de gestos da Xiaomi.
  - Adicionar animação suave na entrada do `X` (fade + slide/scale curto), feedback háptico leve (`HapticFeedbackConstants.KEYBOARD_TAP`) ao entrar na zona de descarte, e encaixe magnético da bolinha centralizada sobre o círculo do `X` enquanto `isOverDismissZone == true` (restaurando o arrasto ao sair da zona).

**Critério de pronto:** código Kotlin limpo sem warnings óbvios, remoção garantida de bolinha + `X` tanto em toque rápido quanto em `ACTION_CANCEL` e `ACTION_STOP`, e `flutter analyze` + `flutter test` passando 100%.

---

## Ordem de Execução e Lançamento (`v1.4.1+6`)

1. **Pacote 1** (Rodapé com versão + atalho de atualização)
2. **Pacote 2** (Barra de navegação dark/light + Edge-to-Edge Xiaomi)
3. **Pacote 3** (Fix e polimento do `X` da bolinha flutuante)
4. **Finalização da versão (`v1.4.1+6`):** atualizar `pubspec.yaml`, atualizar `docs/index.html` (Hero, botão do APK e os 3 cards de `#atualizacoes`), conferir `docs/assets/qr-download.svg`, rodar `flutter analyze` e `flutter test`, fazer commit único na `main` e `git push origin main` para disparar o build e Release do `BaixaAi.apk` no GitHub Actions.
