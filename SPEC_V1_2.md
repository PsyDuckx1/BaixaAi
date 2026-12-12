# SPEC v1.2 — BaixaAi (Android Local APK)

Objetivo: Evoluir o **BaixaAi** com foco em agilidade para compartilhamento sem sujar a galeria, controle real de qualidade de vídeo (com leitura prévia de resoluções disponíveis), tela dedicada de configurações e melhorias na bolinha flutuante e no histórico.

---

## Pacote 1 — Modelos, Configurações & `SettingsScreen`
**Escopo:**
- Evoluir `lib/models/app_settings.dart` (retrocompatível com JSON existente):
  - `themeMode` (`light`, `dark`, `system` — padrão **`light`**; modo escuro = **Midnight Purple**).
  - `hasSeenTutorial` (`bool` — padrão `false`).
  - `defaultQuality` (`best`, `1080`, `720`, `480` — padrão `best`).
  - `defaultShareOnly` (`bool` — padrão `false`).
  - `saveDirectoryMode` (`downloads` = `Downloads/BaixaAi`, `movies` = `Movies/BaixaAi` — padrão `downloads`).
  - `clipboardAutoDetect` (`bool` — padrão `true`).
- Evoluir `lib/models/download_item.dart` (campos opcionais retrocompatíveis):
  - `shareOnly` (`bool`, padrão `false`).
  - `expiresAt` (`DateTime?`).
  - `qualityLabel` (`String?`, ex.: `Melhor`, `720p`).
  - `thumbnailUrl` (`String?`).
  - `durationSeconds` (`int?`).
- Criar `lib/screens/settings_screen.dart` acessível pelo ícone de ajustes na `HomeScreen`:
  - **Aparência:** seletor segmentado **Claro (Padrão)** | **Escuro (Midnight Purple)** | **Sistema** (sincronizado com os overlays nativos).
  - Qualidade padrão de vídeo (`Melhor`, `Até 1080p`, `Até 720p`, `Até 480p`).
  - Padrão do modo **"Só para enviar (não salvar na galeria)"**.
  - Pasta de destino (`Downloads/BaixaAi` ou `Movies/BaixaAi`).
  - Toggles de **Acesso Rápido na tela** (substituindo o termo *"bolinha flutuante"* na UI), **Download automático ao compartilhar** e **Detectar link copiado ao abrir o app**.
  - Seção **Motor yt-dlp & Cache**: última atualização / botão **"Atualizar yt-dlp agora"** e botão **"Limpar cache temporário agora"** (mostrando espaço ocupado).
- Atualizar `lib/services/storage_service.dart` e testes unitários em `test/`.

**Critério de pronto:** `flutter analyze` e `flutter test` passando; configurações persistidas e lidas também pelo lado nativo Kotlin via `SharedPreferences`.

---

## Pacote 2 — Modo "Só para Enviar" (Cache Temporário 1h + `FileProvider`)
**Escopo:**
- Configurar `FileProvider` (`androidx.core.content.FileProvider`) no `AndroidManifest.xml` e `android/app/src/main/res/xml/file_paths.xml` expondo `cache-path` (`shared_temp/`).
- Atualizar `DownloadService.kt`:
  - Receber `shareOnly: Boolean` (e `maxHeight: Int?`) na `Intent` de download.
  - Quando `shareOnly == true`:
    - **Não** gravar no `MediaStore` / Galeria / `Downloads/BaixaAi`.
    - Mover o arquivo final para `cacheDir/shared_temp/<id>/` e gerar `content://` URI via `FileProvider`.
    - Definir `expiresAt = completedAt + 1 hora` (TTL rígido de **1 hora**, independentemente de o usuário compartilhar ou não) e persistir no `DownloadHistoryStore.kt`.
  - Quando `shareOnly == false`: respeitar `saveDirectoryMode` (`Downloads/BaixaAi` ou `Movies/BaixaAi`).
- Implementar limpeza automática de expirados (`TTL = 1h`):
  - Remover arquivos em `cacheDir/shared_temp/` com mais de 1 hora e limpar/atualizar entradas expiradas no histórico ao iniciar o `DownloadService`, ao abrir/retomar o app e sob demanda via `clearTempCache`.
- Implementar `promoteTempToGallery(id)` (via `MethodChannel` e `DownloadService` / helper nativo):
  - Copia o arquivo de `shared_temp/<id>/` para a pasta pública (`MediaStore`), apaga o temporário e atualiza o item no histórico (`shareOnly = false`, `expiresAt = null`).
- Fluxo de compartilhamento pós-download (`shareOnly == true`):
  - **Pela `HomeScreen` (app em primeiro plano):** abrir a Share Sheet do Android automaticamente assim que o download concluir.
  - **Pelo `ShareReceiverActivity` (app em background sem bolinha):** exibir notificação de conclusão com ação direta que abre a Share Sheet ao tocar.

**Critério de pronto:** Downloads com `shareOnly = true` não aparecem na Galeria/Arquivos, expiram após 1 hora, podem ser promovidos para a Galeria dentro da janela de 1 hora e abrem a Share Sheet via `FileProvider`.

---

## Pacote 3 — Qualidade de Vídeo (`res:`) & Preview Real (`getInfo`)
**Escopo:**
- Atualizar `YtdlpEngine.kt`:
  - Suportar `maxHeight: Int?` (`null` = Melhor, `1080`, `720`, `480`) no download de vídeo usando ordenação de resolução compatível com vídeos horizontais e verticais (`-S "res:${maxHeight},ext:mp4:m4a"` com fallback seguro para redes que entregam apenas um stream).
  - Adicionar `fetchVideoInfo(context, url)` usando `YoutubeDL.getInstance().getInfo(...)` retornando:
    - `title`, `thumbnailUrl`, `durationSeconds`
    - Lista de resoluções reais disponíveis (ex.: `720`, `480`, `360`) com tamanho estimado em bytes quando disponível.
- Expor no `MainActivity.kt` (`MethodChannel` `com.socialdownloader/ytdlp`) e `lib/services/downloader_service.dart`:
  - `fetchVideoInfo(String url)`
  - `promoteTempToGallery(String id)`
  - `clearTempCache()` / `getTempCacheStats()`
- Na `HomeScreen`:
  - Ao colar ou digitar uma URL válida, disparar `fetchVideoInfo` em background **sem travar o botão Baixar** (que já fica pronto em `Melhor`).
  - Quando a resposta chegar, exibir mini-card de preview (thumbnail, título, duração) e atualizar a pílula seletora para listar **apenas as resoluções reais daquele vídeo** (ex.: `Melhor (576p)`, `480p`, `360p` com tamanho aproximado), evitando prometer resoluções inexistentes.

**Critério de pronto:** `flutter analyze` e `flutter test` passando; download respeita `maxHeight` em vídeos horizontais e verticais e preview não bloqueia o fluxo rápido.

---

## Pacote 4 — UI Flutter: Tema Claro/Midnight Purple, Controles & Tutorial Spotlight
**Escopo:**
- Criar `lib/theme/app_theme.dart` com tokens unificados (bordas `1dp` sem sombras pesadas, botões/chips em pílula `999dp`, números tabulares e **zero emojis** — apenas ícones vetoriais `Icons.*_rounded`):
  - **Modo Claro (padrão inicial):** fundo `#F6F6FA`, cards `#FFFFFF`, borda `#DCD9E8`, acento `#7C5CFF` + `#0D9488`.
  - **Modo Escuro (Midnight Purple):** fundo `#0D0A14`, cards `#161122`, elevado `#1F1830`, borda `#32284A`, acento `#8A6EFF` + `#2EE6D6`.
- Na `HomeScreen` (`lib/screens/home_screen.dart`):
  - **Top App Bar limpa:** logo **B Traço Único** + título à esquerda; ícone `?` (reabrir tutorial) e engrenagem à direita.
  - **Controles em linha única horizontal:** chips `Vídeo` / `Áudio` e **pílula expansível de qualidade** (`Melhor ▾`) lado a lado sem quebra de texto (oculta quando `Áudio` está selecionado).
  - **Chip estilizado em pílula** `"Só para enviar (não salvar na galeria)"` com ícone vetorial de compartilhar (sem checkbox quadrado padrão).
  - **Faixa compacta "Acesso Rápido"** na área principal (logo abaixo do card de captura), ocupando 1 linha com ícone vetorial e switch direto.
  - **Banner discreto de clipboard:** ao abrir ou retomar o app com URL válida copiada (se `clipboardAutoDetect` ativo), mostrar atalho *"Link do [Plataforma] detectado — Colar?"*.
  - **Busca e filtros rápidos** no histórico (`Todos`, `Só enviar`, `Instagram`, `TikTok`, `X`, `YouTube`, etc.).
- **Tutorial Guiado (Spotlight / Coach Marks):**
  - Exibido na 1ª abertura (`hasSeenTutorial == false`) e reabrível pelo `?`.
  - Aplica *blur*/escurecimento no restante da tela, **trava o scroll e as interações de fundo** e destaca passo a passo: (1) *Só para enviar*, (2) *Acesso Rápido*, (3) *Todos & Temporários*, (4) *Configurações & Temas*.
- No `DownloadItemCard` (`lib/widgets/download_item_card.dart`):
  - Exibir thumbnail (quando disponível) e duração/qualidade selecionada.
  - Botão **Cancelar** para itens em `queued` / `downloading` chamando `cancelDownload(id)`.
  - Para itens `shareOnly` ainda válidos: badge *"Temporário • expira em X min"* + botões **Compartilhar** e **Salvar na galeria**.

**Critério de pronto:** `flutter analyze` e `flutter test` passando; UI responsiva em Modo Claro e Midnight Purple sem emojis e sem regressões no fluxo atual.

---

## Pacote 5 — Acesso Rápido Flutuante & Share Overlay v1.2
**Escopo:**
- Criar `ThemeTokens.kt` espelhando os tokens de **Modo Claro** e **Midnight Purple** lidos de `SharedPreferences`, garantindo **zero emojis** nos overlays nativos (apenas `VectorDrawable` XML).
- Atualizar `FloatingBubbleService.kt` (exibido na UI como **Acesso Rápido**):
  - **Tamanho equilibrado:** círculo de `48dp` com anel de progresso de `3dp`.
  - Incluir **chip estilizado** `"Só enviar"` e **pílula expansível inline** de qualidade (`Melhor ▾` → `Melhor`, `Até 1080p`, `Até 720p`, `Até 480p`) dentro do próprio card (sem `PopupWindow`, evitando conflitos de janela em `TYPE_APPLICATION_OVERLAY`), usando rótulos *"Até..."* para manter abertura instantânea.
  - **Fluxo não-intrusivo para "Só enviar":**
    1. Ao iniciar o download, o ícone recolhe imediatamente para não atrapalhar o usuário.
    2. Ao concluir o download `shareOnly`, exibe uma **micro-pill pulsante `"Pronto"`** centralizada simetricamente `6dp` abaixo do círculo (sem sobrepor e com largura menor ou igual aos `48dp` do círculo) + anel pulsante em `#2EE6D6`/`#0D9488`, **sem bloquear toques ou rolagem**.
    3. No **próximo toque**, abre diretamente a Share Sheet do Android para aquele vídeo (e limpa a pendência; o arquivo continua sujeito ao TTL rígido de 1 hora).
  - **Zona de descarte (`X`) ao arrastar:** alvo circular com `X` na parte inferior central; ao aproximar, destacar em vermelho e, ao soltar em cima, encerrar o `FloatingBubbleService` e atualizar `floatingBubbleEnabled = false` nas preferências (além de ação **"Fechar"** na notificação persistente).
  - Persistir última posição `(x, y)` em `SharedPreferences`.
- Atualizar `ShareReceiverActivity.kt`:
  - Aplicar `ThemeTokens.kt` (Claro / Midnight Purple), controles em linha única, chip **"Só enviar"** e pílula expansível de qualidade (`Melhor`, `Até 1080p`, `Até 720p`, `Até 480p`), inicializados com os valores padrão de `AppSettings`.
- **Prompt amigável de permissão do Acesso Rápido (1ª ativação):**
  - Exibir diálogo/bottom-sheet opcional apresentando o **Acesso Rápido** (`Agora não` / `Permitir`), deixando claro em 1 linha para procurar **BaixaAi** e ativar *Sobrepor a outros apps* (necessário no Android 11+ / Xiaomi MIUI/HyperOS).
  - Ao voltar das configurações do sistema com a permissão concedida, ativar o serviço automaticamente sem exigir novo toque; se o usuário recusar (`Agora não`), não insistir automaticamente.

**Critério de pronto:** Acesso Rápido (`48dp`) e Share Overlay compilam sem erros, respeitam Claro/Midnight Purple sem emojis, não bloqueiam rolagem ao concluir downloads `shareOnly`, e `flutter analyze` + `flutter test` passam 100%.

---

## Pacote 6 — Identidade Visual: Logo "B Traço Único" & Splash Animada
**Escopo:**
- Implementar a logo oficial aprovada **B Traço Único** em formato vetorial com duas variantes de cor:
  - **Modo Claro:** fundo `#EFEAFF`, traço em gradiente `#7C5CFF → #5B3BE8 → #0D9488` e ponta em `#0D9488`.
  - **Modo Escuro (Midnight Purple):** fundo `#1A132B`, traço em gradiente `#8A6EFF → #7C5CFF → #2EE6D6` e ponta em `#2EE6D6`.
- Atualizar o Adaptive Icon do Android (`ic_launcher` / `ic_launcher_round` em `android/app/src/main/res/`) e o widget de marca reutilizável na `HomeScreen`, `ShareReceiverActivity` e `FloatingBubbleService`.
- Implementar **Splash Screen animada** na abertura do app:
  - Ler imediatamente o último `themeMode` salvo (`light`, `dark` ou `system`) para iniciar com o fundo correto (`#F6F6FA` ou `#0D0A14`) sem flash de cor.
  - Exibir animação rápida e suave (*scale + fade* de ~600–900ms) da logo **B Traço Único** na variante correspondente antes de revelar a `HomeScreen`.
- Atualizar `README.md` e `AGENTS.md` com os novos arquivos, nome **Acesso Rápido** e padrão de tema, validando com `flutter analyze` e `flutter test`.

**Critério de pronto:** Ícone adaptativo gerado, Splash respeita o último tema sem flash de cor, e `flutter analyze` + `flutter test` passam 100%.
