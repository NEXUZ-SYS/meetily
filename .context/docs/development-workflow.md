---
type: doc
name: development-workflow
description: Day-to-day engineering processes, branching, and contribution guidelines
category: workflow
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---

# Development Workflow

## Fork Topology

Este clone é um **fork**. Confirme sempre antes de abrir PR:

```bash
git remote -v
# origin    https://github.com/NEXUZ-SYS/meetily.git      (nosso fork)
# upstream  https://github.com/Zackriya-Solutions/meetily.git (projeto original)
```

- Trabalho interno da NEXUZ-SYS: branch a partir de `main` do `origin`, PR para `origin/main`.
- Contribuição de volta ao projeto original: PR para `Zackriya-Solutions/meetily`.
  O `CONTRIBUTING.md` do upstream pede que features saiam de **`devtest`** e voltem para
  `devtest` — não para `main`. A branch `devtest` existe no remoto (`origin/devtest`).
  Respeite a convenção do destino, não a nossa, quando o PR for para o upstream.

## Branching Strategy

Configuração declarada em `.context/.devflow.yaml`:

```yaml
git:
  strategy: branch-flow
  protectedBranches: [main]
  prCli: gh
  branchProtection: true
  versioning: none          # não há bump local no finish do workflow
  autoFinish: { bump: false, commit: true, push: true, merge: true }
```

Prefixos usados no repositório (visíveis em `git branch -a`):

| Prefixo | Uso |
| --- | --- |
| `fix/*` | correção de bug |
| `bug/*` | correção de bug (variante herdada do upstream) |
| `feat/*` | nova funcionalidade |
| `enhance/*` | melhoria de funcionalidade existente |
| `chore/*` | manutenção, build, documentação, contexto |
| `hotfix/*` | correção urgente sobre release |

`main` é protegida: nunca commite direto nela. Crie a branch antes de editar.

## Commit Conventions

Conventional Commits, conforme `CONTRIBUTING.md` e o histórico real:

```
<type>(<scope>): <subject>

fix(summary): normalize English output for non-English transcripts
refactor(summary): share markdown transform flow
fix(macos): restore main window on Dock reopen
chore: version bump to v0.4.0
```

Tipos usados: `feat`, `fix`, `docs`, `style`, `refactor`, `test`, `chore`.
O sufixo `[skip ci]` aparece com frequência em commits que não precisam disparar build.

## Code Conventions

- **Nomenclatura de áudio**: sempre `microphone` e `system` — nunca `input`/`output`.
  Vale para nomes de variáveis, campos de comando Tauri, eventos e mensagens de log.
- **Erros**: Rust usa `anyhow::Result` internamente e converte para `Result<T, String>` na
  fronteira `#[tauri::command]`; o frontend usa `try/catch` com mensagem amigável
  (`sonner` para toasts).
- **Logging quente**: use `perf_debug!` / `perf_trace!` (definidos em
  `frontend/src-tauri/src/lib.rs`) em qualquer caminho de alta frequência — eles somem
  no build de release. Log normal deve carregar contexto de módulo suficiente
  (`app_lib::audio::pipeline`, etc.) para diagnóstico.
- **Caminhos**: use as APIs de path do Tauri (`app.path().app_data_dir()`, `downloadDir`…);
  nunca hardcode diretórios de usuário.
- **TypeScript**: `strict: true` em `frontend/tsconfig.json`; alias `@/*` → `frontend/src/*`.
  Componentes shadcn/ui vão para `frontend/src/components/ui/` (config em `components.json`).
- **Estado global no core**: registre via `app.manage(...)` e leia com `try_state` quando
  o estado puder não existir (caso do primeiro launch, em que `AppState` ainda não foi criado).

## Environment Setup

Pré-requisitos por plataforma:

| Plataforma | Requisitos |
| --- | --- |
| Todas | Rust ≥ 1.77 (`rust-version` no `Cargo.toml`), Node + `pnpm`, `cmake` |
| macOS | Xcode CLT; `.cargo/config.toml` fixa `MACOSX_DEPLOYMENT_TARGET = 14.2` |
| Windows | Visual Studio Build Tools com workload C++ |
| Linux | `cmake`, `llvm`, `libomp` (veja `docs/building_in_linux.md`) |

```bash
cd frontend
pnpm install
```

## Daily Commands

Todos executados dentro de `frontend/` salvo indicação contrária.

```bash
# desenvolvimento com detecção automática de GPU
pnpm run tauri:dev            # → node scripts/tauri-auto.js dev

# só o Next.js (porta 3118), sem shell Tauri
pnpm run dev

# build de produção com detecção automática de GPU
pnpm run tauri:build          # → node scripts/tauri-auto.js build

# lint
pnpm run lint                 # next lint

# scripts de conveniência (macOS/Linux)
./clean_run.sh                # limpa node_modules/.next, pnpm install, next build, tauri dev (RUST_LOG=info)
./clean_run.sh debug          # idem com RUST_LOG=debug (aceita info|debug|trace)
./clean_build.sh              # checa/instala cmake, limpa target/, build de produção
./package-app.sh              # build limpo + bundle em src-tauri/target/release/bundle
./build-gpu.sh  ./dev-gpu.sh  # seleção manual de backend de GPU

# equivalentes Windows
clean_run_windows.bat  clean_build_windows.bat  build-gpu.bat  dev-gpu.bat
```

No core Rust:

```bash
cd frontend/src-tauri
cargo check
cargo test
cargo build --release
```

Na raiz do repositório:

```bash
bash scripts/verify-unit.sh   # wrapper: cd frontend/src-tauri && cargo test "$@"
```

> Não existe `pnpm run test` no `frontend/package.json`. Ver [`testing-strategy.md`](./testing-strategy.md).

## GPU Build Variants

`frontend/scripts/tauri-auto.js` roda `auto-detect-gpu.js` e injeta `-- --features <x>`.
Apple Silicon → `coreml`; macOS Intel → `metal`; Windows/Linux → detecção de
`nvidia-smi`/`rocm-smi`. A variável `TAURI_GPU_FEATURE` força uma feature específica.
No Linux com CUDA o wrapper ainda exporta `CMAKE_CUDA_ARCHITECTURES=75`,
`CMAKE_CUDA_STANDARD=17` e `CMAKE_POSITION_INDEPENDENT_CODE=ON`.

Para escolher manualmente:

```bash
pnpm run tauri:dev:metal | :coreml | :cuda | :vulkan | :hipblas | :openblas | :cpu
pnpm run tauri:build:metal | :coreml | :cuda | :vulkan | :hipblas | :openblas | :cpu
```

Features do Cargo (`frontend/src-tauri/Cargo.toml`): `default = ["platform-default"]`;
manuais `metal`, `coreml`, `cuda`, `vulkan`, `hipblas`, `openblas`, `openmp`.
No macOS, `whisper-rs` já vem com `metal` + `coreml` via dependência target-specific —
não é preciso passar feature.

## Debugging

```bash
RUST_LOG=debug ./clean_run.sh                    # tudo
RUST_LOG=app_lib::audio=debug ./clean_run.sh     # só o subsistema de áudio
RUST_LOG=trace ./clean_run.sh trace              # verboso
```

DevTools do webview: `Cmd+Shift+I` (macOS) / `Ctrl+Shift+I` (Windows/Linux).
O app também expõe um console interno (`console_utils::{show_console, hide_console,
toggle_console}` e `frontend/src/components/ConsoleToggle.tsx`).

## Pull Requests

1. Crie a branch com o prefixo adequado a partir de `main` (ou `devtest`, se o destino
   for o upstream).
2. Rode `bash scripts/verify-unit.sh` e `pnpm run lint` antes de abrir.
3. Abra o PR com o `gh` (é o `prCli` configurado):
   ```bash
   gh pr create --base main --title "fix(audio): ..." --body "..."
   gh pr list --head "$(git branch --show-current)"
   gh pr merge <n> --squash --delete-branch
   ```
4. Preencha o template do `CONTRIBUTING.md` (descrição, issue relacionada, tipo de mudança,
   testes, documentação, checklist).
5. Ao mexer em comando/evento Tauri, atualize também [`data-flow.md`](./data-flow.md)
   e o `invoke_handler!` em `frontend/src-tauri/src/lib.rs`.

## CI Pipeline

`.github/workflows/` tem 8 arquivos. **Todos os gatilhos são `workflow_dispatch` (manual)
ou `workflow_call` — nenhum roda automaticamente em `push` ou `pull_request`.**

| Workflow | Gatilho | O que faz |
| --- | --- | --- |
| `build.yml` | `workflow_call` | job reutilizável: pnpm+cache, Rust stable+cache, deps de SO, Vulkan SDK no Windows, assinatura DigiCert, `tauri build` |
| `build-test.yml` | `workflow_dispatch` | matriz macOS arm64 / ubuntu-22.04 (.deb) / ubuntu-24.04 (AppImage+RPM) / windows, chamando `build.yml` com assinatura |
| `build-devtest.yml` | `workflow_dispatch` | builds não assinados para teste (ver `README_DEVTEST.md`) |
| `build-linux.yml` / `build-macos.yml` / `build-windows.yml` | `workflow_dispatch` | build por plataforma com inputs (debug/release, assinar ou não) |
| `pr-main-check.yml` | `workflow_dispatch` | "Validation Check": lê a versão de `tauri.conf.json`, valida o formato semver e reporta a branch. **Não roda testes nem lint** |
| `release.yml` | `workflow_dispatch` | cria draft release, deriva a tag de `tauri.conf.json` (auto-incrementa sufixo se `vX.Y.Z` já existir), builda e publica |

**Lacuna de plataforma no release**: a matriz do `release.yml` tem apenas
`macos-latest` (`aarch64-apple-darwin`) e `windows-latest` (`x86_64-pc-windows-msvc`).
**Linux não é publicado**, embora `build-test.yml` cubra `ubuntu-22.04` (`.deb`) e
`ubuntu-24.04` (AppImage + RPM). Na prática, usuários Linux precisam compilar do fonte
(`docs/building_in_linux.md`) — coerente com o README, que anuncia binários só para
Windows e macOS. Se um release Linux for necessário, é preciso acrescentar as duas entradas
de `ubuntu-*` à matriz do `release.yml`.

Consequência prática: **não existe gate automático antes do merge**. Nada impede que um PR
que quebre o `cargo test` ou o lint seja mergeado — a verificação é inteiramente local e
depende de disciplina de quem abre o PR. Rodar `bash scripts/verify-unit.sh` e
`pnpm run lint` antes de abrir é a única barreira efetiva hoje. Documentação de apoio dos
workflows: `.github/workflows/WORKFLOWS_OVERVIEW.md`, `README_DEVTEST.md` e
`ACCELERATION_GUIDE.md`.

> Ao ler documentação na raiz, desconfie de `AGENTS.md` (descreve um projeto npm/Jest com
> `dist/` que não é este) e de `CLAUDE.md`, que linka `AUDIO_MODULARIZATION_PLAN.md` —
> arquivo inexistente — e descreve a captura de microfone e a mixagem de forma desatualizada.
> Os documentos em `.context/docs/` foram verificados contra o código.

## Versioning And Release

`versioning: none` no `.devflow.yaml` significa que o fluxo DevFlow **não faz bump local**.
A versão é fonte única em três arquivos que precisam ser atualizados juntos:

- `frontend/package.json` → `"version"`
- `frontend/src-tauri/Cargo.toml` → `[package] version`
- `frontend/src-tauri/tauri.conf.json` → `"version"` (é este que o `release.yml` lê)

`scripts/generate-update-manifest-github.js` e `scripts/test-update-locally.js` ajudam a
validar o `latest.json` consumido pelo plugin de updater.

## DevFlow Verification Contract

```yaml
verify:
  unit: ["bash", "scripts/verify-unit.sh"]
  onTaskComplete: [unit]
```

Ou seja: ao concluir uma task, o DevFlow executa `bash scripts/verify-unit.sh`, que roda
`cargo test` no core Rust. Não há sinal `lint`, `integration` ou `e2e` declarado — se você
adicionar um, registre-o no mesmo arquivo e documente aqui.
