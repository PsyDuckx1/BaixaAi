# BaixaAi Site — Guia Rápido do Projeto (Leitura Obrigatória e Econômica)

Stack: **HTML5 + CSS3 moderno + JavaScript Vanilla** (site estático 100% gratuito, zero frameworks pesados, zero dependências pagas), com hospedagem prevista no **GitHub Pages** e download direto do APK via **GitHub Releases**.

## Ambiente e Prévia Local (NÃO varrer o sistema)

- **Runtime local disponível:** Node.js (`node` no `PATH`) para subir servidor estático na prévia local sem instalar pacotes `npm`.
- **Não executar:** `flutter build`, `./gradlew` ou instalações pesadas de bundlers (Vite/Webpack/React) — este subprojeto é puramente web estático.
- **Validação padrão antes de concluir:**
  - Abrir a prévia local (`http://127.0.0.1:<porta>/`) no navegador.
  - Conferir os temas **Modo Claro** e **Midnight Purple**, layout desktop largo (`>= 1360px`) e mobile, zero erros no console e zero overflow horizontal.

## Regras para Economizar Tokens e Tempo

1. **Escopo mínimo:** leia apenas este `AGENTS.md` e o **Pacote alvo** da `SPEC` vigente em `BaixaAi_Site/specs/`. **Não** varra as pastas do app (`lib/`, `android/`, `test/`) — os tokens de cor e padrões visuais da marca já estão resumidos abaixo.
2. **Arquivos grandes (> 300 linhas) — NUNCA leia inteiro:** use `rg -n` / `Select-String` para localizar a seção ou seletor (`#recursos`, `.hero`, `.phone-frame`, `@media`, etc.) e leia apenas `80–150` linhas ao redor.
3. **Pacotes enxutos:** ao criar ou dividir tarefas em `specs/`, mantenha **2 a 4 arquivos por pacote** (ex.: layout/barrinha flutuante, tratamento de prints, seção de atualizações, ajuste de deploy/Release).
4. **Zero código duplicado e zero bloat:** priorize recursos nativos do navegador (`<dialog>`, `<details>`, `IntersectionObserver`, CSS custom properties) em vez de bibliotecas externas.

## Padrões Visuais e Obrigatórios do Site

- **Direção estética (inspiração de vitrine moderna, identidade própria):**
  - Hero amplo com respiro, seguido de **vitrine visual do app** com animações suaves ligadas ao scroll (sempre respeitando `prefers-reduced-motion`).
  - **Barrinha flutuante em pílula ao rolar a página:** aparece suavemente quando o usuário sai do Hero, mantendo atalhos das seções e o botão **Baixar APK** acessíveis.
  - **Seção de Atualizações (Novidades):** cards limpos destacando a versão atual (ex.: `v1.3.2`) e o que mudou.
  - **Interatividade e acabamento:** carrossel `#telas` com posições dinâmicas + lightbox `<dialog>`, comparador interativo **Claro ↔ Midnight Purple** no Hero, faixa animada contínua de plataformas, brilho sutil seguindo o cursor nos cards, simulador de limpeza de URL, QR Code de download e botão **Compartilhar site** com toast.
  - **Guia de instalação fora da Play Store + FAQ:** passo a passo claro para autorizar *"Instalar apps desconhecidos"* no Android + acordeão nativo (`<details>`).
  - *Nota:* inspirar-se na fluidez, dimensionamento e clareza de páginas como a de download do Chrome, **sem** copiar identidade visual de terceiros.
- **Sincronização obrigatória com lançamentos do app (Versão, Link e QR Code):**
  - Todo botão de download (`[data-apk-download]`) e o QR Code (`docs/assets/qr-download.svg`) devem apontar para o **download direto automático no celular** (`https://github.com/PsyDuckx1/BaixaAi/releases/latest/download/BaixaAi.apk`), para que ao escanear o QR Code o download do `.apk` comece imediatamente.
  - **Sempre que uma nova versão do aplicativo for lançada**, é obrigatório atualizar junto em `docs/index.html` e `docs/assets/`:
    1. Número da versão no badge do Hero (`vX.Y.Z`), no botão `Baixar BaixaAi.apk (vX.Y.Z)` e nos metadados de `#baixar`.
    2. Card **Mais recente** na seção `#atualizacoes` com as novidades da versão.
    3. Link direto do APK e `docs/assets/qr-download.svg` (sempre garantindo que apontam para a versão/Release mais recente; se a URL mudar, regerar `qr-download.svg` obrigatoriamente).
- **Dimensionamento em telas de PC:**
  - Fundo e faixas ocupam `100%` da largura da janela; área de conteúdo centralizada com largura generosa (`>= 1360px` em monitores desktop) e alinhamento vertical consistente entre header, hero e faixa de plataformas.
- **Cores oficiais do BaixaAí (`color-scheme: light dark` + toggle manual):**
  - **Modo Claro (padrão):** fundo `#F6F6FA`, card `#FFFFFF`, elevado `#EFEAFF`, borda `#DCD9E8`, acento `#7C5CFF`, secundário `#0D9488`, texto `#181426` / `#5F5A73`, fundo do logo `#EFEAFF`.
  - **Midnight Purple:** fundo `#0D0A14`, card `#161122`, elevado `#1F1830`, borda `#32284A`, acento `#8A6EFF`, secundário `#2EE6D6`, texto `#F4F2FA` / `#A89EC2`, fundo do logo `#1A132B`.
- **Logotipos vetoriais obrigatórios:**
  - Ícone **B Traço Único** (`48x48`, `rx=14`) + letreiro estilizado **BaixaAí — Traço Único** (`viewBox="30 14 304 62"`, letra `A` em gradiente roxo→turquesa e `i` final com seta de download).
- **Prints reais (`BaixaAi_Site/Imagens/`) e privacidade:**
  - Todo print real do celular deve ter **barra de status (hora, bateria, Wi-Fi, notificações) e barra de navegação removidas/limpas**, além de **desfoque forte** em qualquer conteúdo de outro app ao fundo, rostos ou informações pessoais.
  - Prefira imagens da tela limpa **borda a borda (`9:16`)**, sem moldura de aparelho desenhada na imagem — o CSS do site encaixa na moldura fictícia de smartphone que adapta aos temas Claro e Midnight Purple.
  - Links exibidos em prints podem aparecer apenas com o início visível (parciais), nunca expondo URLs privadas completas.

## Mapa Direto de Arquivos

- **Organização do subprojeto (`BaixaAi_Site/`):**
  - `BaixaAi_Site/AGENTS.md` — este guia rápido e regras do site
  - `BaixaAi_Site/specs/` — especificações temporárias do site (podem ser apagadas periodicamente após concluídas)
  - `BaixaAi_Site/Imagens/` — prints brutos e imagens tratadas do app (8 capturas `9:16` em Claro e Midnight Purple)
- **Código atual do site (prévia na raiz do repo em `docs/`):**
  - `docs/index.html` — estrutura HTML5 semântica, SVG da marca, mockup com prints reais + comparador, carrossel `#telas`, mosaico Bento, `#atualizacoes`, download + QR Code, FAQ e `<dialog>`
  - `docs/styles.css` — tokens Claro/Midnight Purple, layout widescreen (`1360px`), barrinha flutuante, marquee contínuo, spotlight nos cards e acordeão
  - `docs/app.js` — alternador de tema, barrinha flutuante + barra de progresso, carrossel dinâmico, lightbox, comparador, limpeza de URL, spotlight e compartilhamento
  - `docs/assets/qr-download.svg` — QR Code vetorial escaneável apontando para o download direto do `BaixaAi.apk`
  - `docs/assets/screens/` — 8 prints otimizados em PNG sem perda (`540×960`)
  - `docs/favicon.svg` — favicon vetorial B Traço Único adaptável ao tema

## Fluxo de Trabalho e Prompts Padrão

- **Executar 1 pacote em um chat zerado:**
  ```text
  Leia BaixaAi_Site/AGENTS.md e execute apenas o Pacote <N> de BaixaAi_Site/specs/<ARQUIVO_SPEC>.md. Leia só os trechos necessários dos arquivos existentes e valide na prévia local. Não dê git push ainda.
  ```
- **Antes de publicar no GitHub (quando o site estiver aprovado):**
  1. Deixar o repositório público no GitHub (ou publicar em repositório público próprio do site).
  2. Configurar o workflow em `.github/workflows/build-android-apk.yml` para publicar `BaixaAi.apk` em **GitHub Releases** (link fixo público `releases/latest/download/BaixaAi.apk`).
  3. Ativar **GitHub Pages** apontando para a pasta do site (`docs/` na branch `main`).
