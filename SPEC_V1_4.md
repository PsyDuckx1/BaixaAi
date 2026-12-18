# SPEC v1.4 — BaixaAi (Atualizador Interno + Assinatura Fixa de Release)

Objetivo: Adicionar um **atualizador interno (in-app updater)** integrado ao **GitHub Releases** (`PsyDuckx1/BaixaAi`) para que o usuário possa verificar, baixar e instalar novas versões diretamente pelo app sem precisar abrir o site, além de preparar a **assinatura fixa do APK (keystore de release)** para permitir atualizações por cima da versão instalada sem conflito de assinatura.

---

## Arquitetura Resumida

- **Fonte das atualizações:** GitHub Releases API pública (`https://api.github.com/repos/PsyDuckx1/BaixaAi/releases/latest`), buscando o asset `BaixaAi.apk` (fallback: `https://github.com/PsyDuckx1/BaixaAi/releases/latest/download/BaixaAi.apk`).
- **Canais Flutter ↔ Android:**
  - `MethodChannel`: `com.socialdownloader/updater`
  - `EventChannel`: `com.socialdownloader/updater_progress`
- **Armazenamento temporário do APK:** `cacheDir/app_updates/BaixaAi-update.apk` exposto via `FileProvider` (`${applicationId}.fileprovider`) com limpeza automática de APKs antigos ao abrir o app.
- **Dependências extras no `pubspec.yaml`:** **nenhuma** (usar `dart:io` `HttpClient` no Dart e `HttpURLConnection` + `FileProvider` + `PackageManager` no Android nativo).

---

## Pacote 1 — Motor Nativo de Atualização no Android (Kotlin)

**Arquivos alvo (4 arquivos):**
1. `android/app/src/main/AndroidManifest.xml`
2. `android/app/src/main/res/xml/file_paths.xml`
3. `android/app/src/main/kotlin/com/socialdownloader/app/AppUpdater.kt` *(novo)*
4. `android/app/src/main/kotlin/com/socialdownloader/app/MainActivity.kt`

**Escopo:**
- **`AndroidManifest.xml`:** adicionar `<uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES" />`.
- **`file_paths.xml`:** adicionar `<cache-path name="app_updates" path="app_updates/" />` mantendo o `<cache-path name="shared_temp" path="shared_temp/" />` existente.
- **`AppUpdater.kt`:** criar objeto/helper nativo responsável por:
  - `getInstalledVersion(context)`: ler `versionName` e `versionCode` via `PackageManager` (compatível com API 24–35+, usando `PackageInfoCompat.getLongVersionCode`).
  - `canInstallPackages(context)`: retornar `true` em API < 26 e `context.packageManager.canRequestPackageInstalls()` em API 26+.
  - `openInstallPermissionSettings(context)`: abrir `Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${context.packageName}"))` com `FLAG_ACTIVITY_NEW_TASK`.
  - `downloadApk(context, url, onEvent)`:
    - Criar `File(context.cacheDir, "app_updates")` e baixar para `BaixaAi-update.apk.part` via `HttpURLConnection` (com `instanceFollowRedirects = true` + tratamento manual de redirects HTTP→HTTPS se necessário, header `User-Agent: BaixaAi-Updater`, `connectTimeout = 15_000`, `readTimeout = 30_000`).
    - Emitir eventos de progresso throttled (~100ms ou a cada 1%): `status = "downloading"`, `progress` (`0.0..1.0` ou `-1.0` se `contentLength <= 0`), `downloadedBytes`, `totalBytes`.
    - Suportar cancelamento via `cancelDownload()` (interrompe loop, apaga `.part`, emite `status = "cancelled"`).
    - Validar tamanho > 0 e assinatura mágica ZIP/APK (`0x50 0x4B` / `"PK"`) antes de renomear atomicamente para `BaixaAi-update.apk` e emitir `status = "completed"` com `filePath`.
    - Em caso de falha, apagar `.part` e emitir `status = "failed"` com mensagem amigável em português.
  - `installApk(context, filePath)`:
    - Validar que o arquivo existe e está dentro de `cacheDir/app_updates` (evitar path traversal).
    - Se `!canInstallPackages(context)`, retornar `false`.
    - Gerar `Uri` com `FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)` e abrir `Intent(Intent.ACTION_VIEW)` com `setDataAndType(uri, "application/vnd.android.package-archive")` e flags `FLAG_GRANT_READ_URI_PERMISSION or FLAG_ACTIVITY_NEW_TASK`. Retornar `true`.
  - `cleanupUpdateCache(context)`: remover APKs antigos em `cacheDir/app_updates` quando não houver download em andamento.
- **`MainActivity.kt`:**
  - Registrar `MethodChannel("com.socialdownloader/updater")` com os métodos:
    - `getInstalledVersion` → `mapOf("versionName" to ..., "versionCode" to ...)`
    - `canInstallPackages` → `Boolean`
    - `openInstallPermissionSettings` → `Boolean`
    - `downloadUpdateApk` (`url: String`) → dispara download em executor dedicado e retorna `true`
    - `cancelUpdateDownload` → `Boolean`
    - `installApk` (`filePath: String`) → `Boolean`
  - Registrar `EventChannel("com.socialdownloader/updater_progress")` encaminhando os eventos de download na main thread (`mainHandler.post`).
  - Agendar `AppUpdater.cleanupUpdateCache(applicationContext)` no `onCreate` em background.

**Critério de pronto:** Canais nativos registrados e compilando sem erros, `flutter analyze` e `flutter test` passando.

---

## Pacote 2 — Models, Comparador SemVer e `AppUpdateService` (Dart)

**Arquivos alvo (4 arquivos):**
1. `lib/models/app_update_info.dart` *(novo)*
2. `lib/services/storage_service.dart`
3. `lib/services/app_update_service.dart` *(novo)*
4. `test/app_update_service_test.dart` *(novo)*

**Escopo:**
- **`lib/models/app_update_info.dart`:**
  - `InstalledAppVersion({required String versionName, required int versionCode})`.
  - `AppUpdateInfo({required String currentVersion, required String latestVersion, required String tagName, required String downloadUrl, required int? apkSizeBytes, required String releaseNotes, required DateTime? publishedAt, required bool hasUpdate})`.
  - `enum UpdateDownloadStatus { idle, downloading, completed, failed, cancelled }`.
  - `UpdateDownloadProgress({required UpdateDownloadStatus status, required double progress, required int downloadedBytes, required int totalBytes, String? filePath, String? error})`.
  - Função pura `int compareSemver(String a, String b)`:
    - Normaliza removendo prefixo `v`/`V` e sufixo `+build` / `-prerelease`.
    - Compara numericamente `major`, `minor`, `patch` (ex.: `1.10.0 > 1.9.0`, `1.4.0 > 1.3.2`, `1.3.2 == 1.3.2`).
- **`lib/services/storage_service.dart`:**
  - Adicionar persistência simples via `SharedPreferences` para:
    - `loadLastUpdateCheckAt()` / `saveLastUpdateCheckAt(DateTime)` (chave `last_update_check_at`)
    - `loadIgnoredUpdateVersion()` / `saveIgnoredUpdateVersion(String?)` (chave `ignored_update_version`)
- **`lib/services/app_update_service.dart`:**
  - Encapsular `MethodChannel('com.socialdownloader/updater')` e `EventChannel('com.socialdownloader/updater_progress')`.
  - Permitir injeção opcional de `StorageService` e callback HTTP (`Future<String> Function(Uri)? httpGet`) para facilitar testes unitários sem rede real.
  - `getInstalledVersion()`: chama `getInstalledVersion` no canal nativo (com fallback seguro em ambientes de teste/non-Android).
  - `checkForUpdate({bool force = false})`:
    - Se `!force`, verificar se `lastUpdateCheckAt` foi há menos de **6 horas** — se sim, retornar `null` sem bater na API.
    - Fazer GET em `https://api.github.com/repos/PsyDuckx1/BaixaAi/releases/latest` com headers `Accept: application/vnd.github+json` e `User-Agent: BaixaAi-App` (timeout 10s).
    - Ignorar se `draft == true` ou `prerelease == true`.
    - Extrair `tag_name`, `body` (notas limpas), `published_at` e procurar asset cujo `name` seja `BaixaAi.apk` (ou termine com `.apk`); se não encontrar, usar fallback `https://github.com/PsyDuckx1/BaixaAi/releases/latest/download/BaixaAi.apk`.
    - Salvar `lastUpdateCheckAt = DateTime.now()`.
    - Calcular `hasUpdate = compareSemver(latestVersion, currentVersion) > 0`.
    - Se `!force` e `hasUpdate` e `ignoredUpdateVersion == latestVersion`, retornar `null`.
    - Retornar `AppUpdateInfo`.
  - Expor `ignoreVersion(String version)`, `clearIgnoredVersion()`, `canInstallPackages()`, `openInstallPermissionSettings()`, `startDownload(String url)`, `cancelDownload()`, `installApk(String filePath)` e `Stream<UpdateDownloadProgress> get progressStream`.
- **`test/app_update_service_test.dart`:**
  - Testar `compareSemver` (casos básicos, `v` prefix, `+build`, multi-dígito `1.10.0 > 1.9.0`).
  - Testar parsing da resposta do GitHub Releases (com asset `BaixaAi.apk`, fallback de URL, `prerelease`/`draft` ignorados).
  - Testar throttle de 6h (`force: false` pula chamada; `force: true` ignora throttle e ignora versão ignorada).
  - Testar chamadas de `MethodChannel` (`getInstalledVersion`, `canInstallPackages`, `installApk`).

**Critério de pronto:** `flutter analyze` e `flutter test` passando 100%, incluindo todos os testes novos do `app_update_service_test.dart`.

---

## Pacote 3 — UI do Atualizador (BottomSheet, HomeScreen e SettingsScreen)

**Arquivos alvo (4 arquivos):**
1. `lib/widgets/app_update_sheet.dart` *(novo)*
2. `lib/screens/home_screen.dart` *(ler apenas `initState` e helpers de inicialização — arquivo > 400 linhas)*
3. `lib/screens/settings_screen.dart` *(ler apenas a seção final a partir da linha ~465 — arquivo > 400 linhas)*
4. `test/app_update_ui_test.dart` *(novo)*

**Escopo:**
- **`lib/widgets/app_update_sheet.dart`:**
  - Função `Future<void> showAppUpdateSheet(BuildContext context, {required AppUpdateInfo updateInfo, required AppUpdateService updateService, bool allowIgnore = false})`.
  - BottomSheet Material 3 seguindo os tokens de `AppThemeTokens` (Modo Claro `#F6F6FA` e Midnight Purple `#0D0A14`), respeitando `SafeArea` / `Edge-to-Edge`.
  - Conteúdo:
    - Ícone/badge de atualização + título **"Nova versão disponível"** + pill `v<atual> → v<nova>` e tamanho do APK formatado (ex.: `~64 MB`, se disponível).
    - Caixa rolável com as notas da atualização (`releaseNotes`, com fallback *"Melhorias gerais e correções de estabilidade."* quando vazio).
    - Estados:
      - **Inicial:** botão primário **"Atualizar agora"**, botão secundário **"Depois"** e (quando `allowIgnore == true`) botão discreto **"Ignorar esta versão"**.
      - **Baixando:** `LinearProgressIndicator` (determinado ou indeterminado se `progress < 0`), percentual + bytes baixados/totais, botão **"Cancelar"**. Impedir fechamento acidental por gesto enquanto baixa (`isDismissible: false` ou confirmação/cancelamento limpo).
      - **Permissão pendente (Android 8+):** explicação curta (*"Permita que o BaixaAí instale atualizações nas configurações do Android."*), botão **"Autorizar instalação"** que chama `openInstallPermissionSettings()`. Usar `WidgetsBindingObserver`: quando o app voltar para `AppLifecycleState.resumed`, checar `canInstallPackages()` e, se concedida, disparar `installApk(downloadedFilePath)` automaticamente.
      - **Pronto para instalar:** botão **"Instalar agora"** (caso o usuário feche o instalador do sistema e queira reabrir).
      - **Erro:** mensagem amigável + botão **"Tentar novamente"**.
- **`lib/screens/home_screen.dart`:**
  - Injetar `AppUpdateService?` opcional no construtor (default `AppUpdateService()`), facilitando testes.
  - Após o primeiro frame (e somente quando o `SpotlightTutorial` não estiver aberto), executar checagem silenciosa `checkForUpdate(force: false)` em `try/catch` silencioso (nunca exibir erro de rede na abertura). Se retornar `hasUpdate == true` e `mounted`, chamar `showAppUpdateSheet(..., allowIgnore: true)`.
- **`lib/screens/settings_screen.dart`:**
  - Injetar `AppUpdateService?` opcional no construtor (default `AppUpdateService()`).
  - Adicionar seção **"Atualizações do App"** (abaixo de `Motor yt-dlp & Cache`), contendo:
    - Versão atual instalada (`BaixaAi vX.Y.Z`) e data da última verificação.
    - Botão **"Verificar atualizações"** com estado de loading.
    - Ao tocar: chama `checkForUpdate(force: true)`:
      - Se `hasUpdate == true`: abre `showAppUpdateSheet(..., allowIgnore: false)`.
      - Se `hasUpdate == false`: exibe `SnackBar` *"Você já está na versão mais recente (vX.Y.Z)."*.
      - Em erro de rede: exibe `SnackBar` amigável *"Não foi possível verificar atualizações agora. Verifique sua conexão."*
- **`test/app_update_ui_test.dart`:**
  - Testar `AppUpdateSheet` nos estados inicial, baixando (progresso), permissão necessária e erro/retry.
  - Testar o botão **"Verificar atualizações"** na `SettingsScreen` (cenário atualizado e cenário com atualização disponível abrindo o sheet).

**Critério de pronto:** `flutter analyze` e `flutter test` passando 100%, respeitando Modo Claro e Midnight Purple e sem interferir no `SpotlightTutorial`.

---

## Pacote 4 — Assinatura Fixa do APK (Keystore de Release) no Gradle & CI

**Arquivos alvo (3 arquivos):**
1. `android/app/build.gradle.kts`
2. `.github/workflows/build-android-apk.yml`
3. `.gitignore`

**Escopo:**
- **`android/app/build.gradle.kts`:**
  - Ler propriedades de assinatura de `android/key.properties` (se existir) **ou** de variáveis de ambiente (`ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`).
  - Quando a keystore estiver configurada e o arquivo existir, configurar `signingConfigs.create("release")` e aplicá-la em `buildTypes.release`.
  - Quando não estiver configurada (desenvolvimento local sem secrets), manter fallback seguro para `signingConfigs.getByName("debug")` com log informativo no Gradle.
- **`.github/workflows/build-android-apk.yml`:**
  - Adicionar passo antes do `Build release APK (arm64)` que, quando o secret `ANDROID_KEYSTORE_BASE64` estiver definido, decodifica a keystore para `android/release-keystore.jks` e exporta `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` e `ANDROID_KEY_PASSWORD` via `GITHUB_ENV`.
  - Garantir limpeza do arquivo `.jks` após o build (`if: always()`).
- **`.gitignore`:**
  - Adicionar entradas explícitas para `android/key.properties`, `android/*.jks` e `android/*.keystore` para evitar vazamento acidental de credenciais.

**Configuração única dos Secrets no GitHub (feita pelo usuário após o Pacote 4):**
- Gerar keystore 1 única vez localmente:
  ```bash
  keytool -genkey -v -keystore baixaai-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias baixaai
  ```
- Converter para Base64 e cadastrar nos Secrets do repositório (`Settings → Secrets and variables → Actions`):
  - `ANDROID_KEYSTORE_BASE64`
  - `ANDROID_KEYSTORE_PASSWORD`
  - `ANDROID_KEY_ALIAS` (`baixaai`)
  - `ANDROID_KEY_PASSWORD`

**Critério de pronto:** Workflow YAML válido, `build.gradle.kts` válido com fallback local preservado, `.gitignore` protegendo keystores, e `flutter analyze` / `flutter test` passando.

---

## Ordem de Execução e Lançamento (v1.4.0+5)

1. Executar **Pacote 1** (Nativo Kotlin) → validar.
2. Executar **Pacote 2** (Models + Service + Testes unitários) → validar.
3. Executar **Pacote 3** (UI + Integração Home/Settings + Testes de widget) → validar.
4. Executar **Pacote 4** (Assinatura fixa Gradle + CI + `.gitignore`) → validar.
5. Cadastrar os 4 Secrets da keystore no GitHub.
6. Finalizar versão **v1.4.0+5** (atualizar `pubspec.yaml`, atualizar `docs/index.html` — incluindo a caixa `.updates-grid` em `#atualizacoes` mantendo os 3 cards mais recentes: `v1.4.0`, `v1.3.2` e `v1.3.0` —, commit único e `git push origin main`).
