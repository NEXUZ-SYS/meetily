---
type: doc
name: tooling
description: Scripts, IDE settings, automation, and developer productivity tips
category: tooling
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---

# Tooling

## Toolchain Overview

| Camada | Ferramenta | Onde está declarada |
| --- | --- | --- |
| Gerenciador de pacotes JS | **pnpm** (`pnpm-lock.yaml`) | `frontend/` |
| Framework de UI | Next.js 14.2 (`output: 'export'`) | `frontend/next.config.js` |
| Shell desktop | Tauri CLI 2.x (`@tauri-apps/cli`) | `frontend/package.json` (devDeps) |
| Build Rust | cargo, edition 2021, `rust-version = 1.77` | `Cargo.toml` (workspace) e `frontend/src-tauri/Cargo.toml` |
| Estilo | Tailwind 3.4 + PostCSS + Autoprefixer + shadcn/ui | `frontend/tailwind.config.js`, `postcss.config.js`, `components.json` |
| Lint | `next lint` (ESLint flat config) | `frontend/eslint.config.mjs` |
| Tipos | TypeScript 5.7, `strict: true` | `frontend/tsconfig.json` |
| Contexto de IA | dotcontext (MCP) + DevFlow | `.context/` |

## pnpm Scripts

Todos em `frontend/package.json`:

```bash
pnpm run dev             # next dev -p 3118
pnpm run build           # next build (gera out/, consumido por frontendDist)
pnpm run export          # next export
pnpm run start           # next start -p 3118
pnpm run lint            # next lint
pnpm run tauri           # passthrough para a CLI do Tauri
pnpm run tauri:dev       # node scripts/tauri-auto.js dev    ← recomendado
pnpm run tauri:build     # node scripts/tauri-auto.js build   ← recomendado
pnpm run tauri:dev:{cpu,cuda,vulkan,metal,coreml,openblas,hipblas}
pnpm run tauri:build:{cpu,cuda,vulkan,metal,coreml,openblas,hipblas}
```

Não existe script `test`. Ver [`testing-strategy.md`](./testing-strategy.md).

`pnpm.overrides` no `package.json` fixa `prosemirror-model`, `-state`, `-view`,
`-transform` e `-tables` em versões exatas. Isso é **obrigatório**: BlockNote, Remirror e
TipTap compartilham ProseMirror e duas instâncias do mesmo pacote quebram o editor em
runtime. O `next.config.js` reforça o mesmo com aliases de webpack resolvidos a partir de
`@tiptap/pm`. Se você mexer em qualquer dependência de editor, valide o editor de notas.

## GPU Auto-Detection

Dois scripts Node em `frontend/scripts/`:

- **`auto-detect-gpu.js`** — imprime o nome da feature adequada: `coreml` (Apple Silicon),
  `metal` (macOS Intel), e nos demais SOs verifica `nvidia-smi`/`rocm-smi` e ferramentas
  Vulkan para escolher `cuda`, `hipblas`, `vulkan` ou nada.
- **`tauri-auto.js`** — usa o resultado acima (ou `TAURI_GPU_FEATURE`, que tem prioridade),
  monta `tauri <dev|build> -- --features <x>` e, no Linux com CUDA, exporta
  `CMAKE_CUDA_ARCHITECTURES=75`, `CMAKE_CUDA_STANDARD=17` e
  `CMAKE_POSITION_INDEPENDENT_CODE=ON`.

```bash
TAURI_GPU_FEATURE=vulkan pnpm run tauri:dev   # força uma feature
node scripts/auto-detect-gpu.js               # só diagnosticar (a partir de frontend/)
```

## Build And Run Scripts

Em `frontend/` (macOS/Linux):

| Script | O que faz |
| --- | --- |
| `clean_run.sh [info\|debug\|trace]` | exporta `RUST_LOG`, apaga `node_modules/.next/.pnp.cjs/out`, `pnpm install`, `pnpm run build`, `pnpm run tauri dev` |
| `clean_build.sh [nível]` | garante `cmake` (instala/atualiza via Homebrew), limpa `target/`, `src-tauri/target`, `src-tauri/gen`, e faz `pnpm run tauri build` |
| `package-app.sh` | build limpo + bundle em `src-tauri/target/release/bundle` |
| `build-gpu.sh` / `dev-gpu.sh` | seleção manual e interativa do backend de GPU |

Equivalentes Windows: `clean_run_windows.bat`, `clean_build_windows.bat`, `build-gpu.bat`,
`dev-gpu.bat`, `build.bat`. `frontend/scripts/load-env.ps1` carrega um `.env` para a sessão
do PowerShell (útil para variáveis de assinatura).

> `clean_run.sh` apaga `node_modules` a cada execução — é um "reset completo", não um
> `dev` do dia a dia. Para o loop rápido use `pnpm run tauri:dev`.

## Rust Tooling

```bash
cd frontend/src-tauri
cargo check                       # feedback rápido de compilação
cargo test                        # testes unitários inline (sinal verify.unit do projeto)
cargo build --release             # release com features padrão da plataforma
cargo build --release --features cuda|vulkan|metal|coreml|hipblas|openblas|openmp
```

> Os comandos acima são os do projeto, documentados a partir de `Cargo.toml`,
> `scripts/verify-unit.sh` e do `.devflow.yaml` — **não** de execução. A toolchain Rust
> (`cargo`/`rustc`/`rustup`) não estava instalada na máquina onde este documento foi
> escrito. Instale via [rustup](https://rustup.rs) antes de esperar que qualquer um deles rode.

Detalhes que afetam o build:

- **`frontend/src-tauri/build.rs`** imprime `cargo:warning=` com o diagnóstico de GPU
  (inclusive sugerindo a feature quando detecta `nvidia-smi`/`rocm-smi`), **baixa e
  empacota o binário do FFmpeg** (`build/ffmpeg.rs` → `ensure_ffmpeg_binary`) e no macOS
  linka `AVFoundation`, `Cocoa` e `Foundation`.
- **`frontend/src-tauri/.cargo/config.toml`** fixa `MACOSX_DEPLOYMENT_TARGET = 14.2`
  e `CMAKE_OSX_DEPLOYMENT_TARGET = 14.2`, com `-mmacosx-version-min=14.2` nos targets Apple.
- **`[patch.crates-io]`** no `Cargo.toml` do app aponta `cpal` e `esaxx-rs` para forks
  git específicos. Não substitua por versões do crates.io sem testar áudio.
- Dependências git sem versão publicada: `silero_rs` (rev `26a6460`), `cidre`
  (rev `a9587fa`), `ffmpeg-sidecar` (branch `main`).
- `llama-helper` compila com `lto = true`, `codegen-units = 1` e `opt-level = "s"`
  (otimizado para tamanho e tempo de carga do sidecar).

## Linting And Formatting

`pnpm run lint` executa `next lint` sobre `frontend/eslint.config.mjs`, que usa `FlatCompat`
para estender `next/core-web-vitals` e `next/typescript`.

> **Lacuna real**: `eslint`, `eslint-config-next` e `@eslint/eslintrc` **não estão em
> `devDependencies`**. Em uma instalação limpa, `next lint` vai propor instalar o ESLint
> em vez de rodar. Declarar essas dependências é uma correção de baixo custo e alto valor.

Não há Prettier nem `rustfmt.toml` configurados; formatação segue o padrão de cada
ferramenta (`cargo fmt` usa o default do rustfmt).

## Styling Stack

- `frontend/tailwind.config.js` (CommonJS) é o arquivo **efetivo** — é o referenciado por
  `components.json` e usa `darkMode: ['class']` com tokens `hsl(var(--*))`.
- `frontend/tailwind.config.ts` e `frontend/postcss.config.mjs` são duplicatas mais antigas
  e divergentes (o `.ts` usa `var(--background)` cru, o `.mjs` não inclui autoprefixer).
  **Ao ajustar tema, edite os `.js`**; considere remover os duplicados.
- shadcn/ui: estilo `new-york`, `baseColor: neutral`, ícones `lucide`, aliases
  `@/components`, `@/lib/utils`, `@/components/ui`, `@/hooks`.
- Fonte: `Source_Sans_3` via `next/font/google`, exposta como `--font-source-sans-3`.

## Repository Utility Scripts

Em `scripts/` (raiz):

| Script | Uso |
| --- | --- |
| `verify-unit.sh` | `bash scripts/verify-unit.sh [args]` → `cd frontend/src-tauri && cargo test "$@"`. É o sinal `verify.unit` do DevFlow |
| `generate-update-manifest-github.js` | `node scripts/generate-update-manifest-github.js <versão> [bundle-dir] [saída] [notas]` — gera o `latest.json` do updater a partir dos bundles locais |
| `test-update-locally.js` | `node scripts/test-update-locally.js` — sobe um servidor HTTP local servindo `latest.json` para testar o fluxo OTA antes de publicar. Requer apontar o endpoint do updater em `tauri.conf.json` para `http://localhost:8080/latest.json` |
| `inject_transcript.py` | `python inject_transcript.py --csv transcript.csv --title "..."` — injeta transcript de CSV direto no SQLite, criando uma reunião idêntica a uma gravada. Excelente para testar sumarização sem gravar áudio |

## Debugging Tools

```bash
RUST_LOG=debug ./clean_run.sh                  # log completo
RUST_LOG=app_lib::audio=debug ./clean_run.sh   # filtra por módulo
RUST_LOG=app_lib::summary=trace ./clean_run.sh
```

- DevTools do webview: `Cmd+Shift+I` / `Ctrl+Shift+I`.
- Console interno do app: `frontend/src/components/ConsoleToggle.tsx` +
  comandos `console_utils::{show_console, hide_console, toggle_console}`.
- Diagnóstico de áudio: `frontend/src-tauri/src/audio/diagnostics.rs` expõe
  `log_device_capabilities`, `log_detection_summary`, `log_buffer_health`,
  `log_mixer_status`, `log_performance_summary`.
- Em caminho quente, use `perf_debug!`/`perf_trace!` (`frontend/src-tauri/src/lib.rs`),
  que somem no build de release, e o `AudioMetricsBatcher`
  (`frontend/src-tauri/src/audio/batch_processor.rs`) em vez de logar por chunk.
- Notas de otimização já aplicadas estão em
  `frontend/src-tauri/LOGGING_OPTIMIZATIONS.md` e `frontend/src-tauri/CLEANUP_PLAN.md`.

## CI Tooling

`.github/workflows/build.yml` é o job reutilizável e resume o toolchain de CI:
`pnpm/action-setup` com cache do store, `actions/setup-node`, `dtolnay/rust-toolchain`
stable com `Swatinem/rust-cache`, dependências de SO por distro, Vulkan SDK no Windows,
DigiCert KeyLocker para assinatura e `tauri-action` para o bundle.
Lembre: **nenhum workflow dispara em `push`/`pull_request`** — todos são
`workflow_dispatch`/`workflow_call`, e nenhum executa `cargo test` ou `next lint`.

Cobertura de plataforma difere entre os workflows:

| Workflow | macOS ARM | Windows | Linux |
| --- | --- | --- | --- |
| `build-test.yml` | sim | sim | sim (`.deb` em 22.04; AppImage + RPM em 24.04) |
| `release.yml` | sim | sim | **não** |

Ou seja, o release publicado não inclui artefatos Linux — usuários dessa plataforma
compilam do fonte (`docs/building_in_linux.md`).

## Context Tooling (dotcontext / DevFlow)

`.context/` é o contexto compartilhado entre ferramentas de IA:

```
.context/
  .devflow.yaml      # estratégia git, contrato verify, autoFinish, mempalace, orquestrador
  routines.json      # rotina "context-maintenance" a cada 7 dias (/devflow:devflow-doctor)
  docs/              # estes 8 documentos + README.md (índice)
  agents/            # 14 playbooks de agente especialista
  skills/            # 11 skills (api-design, bug-investigation, code-review, …)
  config/            # policy.json, sensors.json
  cache/semantic/    # cache da análise semântica
  runtime/sessions/  # estado de sessão
```

O contrato de verificação (`verify.unit → scripts/verify-unit.sh`, disparado em
`onTaskComplete`) é o que amarra o DevFlow ao `cargo test`. `runtimes: [claude, omp, opencode]`
indica para quais ferramentas o contexto é exportado. O arquivo `.devflow-language` na raiz
fixa `pt-BR` como idioma das interações.

## Known Tooling Gaps

1. **ESLint não instalável a partir do `package.json`** — falta declarar `eslint`,
   `eslint-config-next` e `@eslint/eslintrc`.
2. **Sem runner de teste JS declarado** — dois arquivos usam `bun:test` sem Bun no projeto.
3. **Configs duplicadas** — `tailwind.config.{js,ts}` e `postcss.config.{js,mjs}` divergem.
4. **`main` órfão no `package.json`** — aponta para `electron/main.js`, que não existe;
   herança de uma fase anterior do projeto.
5. **CI não roda lint nem teste** — a verificação hoje é responsabilidade do dev local,
   e nenhum workflow dispara em PR.
6. **`release.yml` não publica Linux** — ver tabela de cobertura acima.
7. **Updater aponta para o upstream** — `plugins.updater.endpoints` e a `pubkey` em
   `frontend/src-tauri/tauri.conf.json` referenciam
   `Zackriya-Solutions/meeting-minutes`. Um build do fork distribuído com essa configuração
   se auto-atualiza para o binário do upstream. Decisão pendente: trocar endpoint e gerar
   novo par de chaves minisign, ou desativar o updater nos builds do fork.

## Documentation Sources To Distrust

Ao buscar contexto na raiz do repositório, dois arquivos **não** são fonte confiável:

- **`AGENTS.md`** — scaffold genérico não adaptado: fala em `npm install`, `npm run test`
  com Jest e bundle CommonJS em `dist/`. Nada disso existe aqui (o projeto usa pnpm, não
  tem script `test` e não tem `dist/`). O "Repository map" é literalmente
  "explain what lives here" por item.
- **`CLAUDE.md`** — útil no geral, mas contém erros verificados: linka
  `AUDIO_MODULARIZATION_PLAN.md` (arquivo inexistente), descreve ducking por RMS e janela
  de 50 ms que não correspondem ao `pipeline.rs` atual, e aponta a captura de microfone
  para `audio/capture/microphone.rs`, que é um stub com `TODO`.

Os documentos em `.context/docs/` foram conferidos contra o código-fonte; prefira-os.
