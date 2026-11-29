---
type: doc
name: project-overview
description: High-level overview of the project, its purpose, and key components
category: overview
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---

# Project Overview

## Purpose

**Meetily** é um assistente de reuniões *privacy-first*: captura o áudio de uma reunião
(microfone + áudio do sistema), transcreve em tempo real e gera um resumo estruturado —
tudo rodando na máquina do usuário. Nenhum dado de reunião precisa sair do dispositivo:
transcrição (Whisper/Parakeet), banco (SQLite) e até o LLM de sumarização (sidecar
`llama-helper`) podem operar 100% offline. Provedores de nuvem (Claude, Groq, OpenAI,
OpenRouter) são opcionais e explicitamente configurados pelo usuário.

Versão atual: **0.4.0** (`frontend/package.json`, `frontend/src-tauri/Cargo.toml` e
`frontend/src-tauri/tauri.conf.json` — os três precisam ficar em sincronia).
Licença MIT. Identificador do bundle: `com.meetily.ai`.

## What The Product Delivers

| Capacidade | Onde vive |
| --- | --- |
| Captura de mic + áudio do sistema | `frontend/src-tauri/src/audio/stream.rs` (`AudioStream`, `AudioStreamManager`) + `frontend/src-tauri/src/audio/capture/` |
| Mixagem e detecção de fala (VAD) | `frontend/src-tauri/src/audio/pipeline.rs` |
| Transcrição local (Whisper e Parakeet) | `frontend/src-tauri/src/whisper_engine/`, `frontend/src-tauri/src/parakeet_engine/` |
| Sumarização por template | `frontend/src-tauri/src/summary/` + `frontend/src-tauri/templates/*.json` |
| LLM local embutido (GGUF) | `llama-helper/src/main.rs` (sidecar) + `frontend/src-tauri/src/summary/summary_engine/` |
| Persistência de reuniões | `frontend/src-tauri/src/database/` + `frontend/src-tauri/migrations/` |
| Recuperação de transcrição pós-crash | `frontend/src/services/indexedDBService.ts` + `frontend/src-tauri/src/audio/incremental_saver.rs` |
| Importar áudio existente / retranscrever | `frontend/src-tauri/src/audio/import.rs`, `frontend/src-tauri/src/audio/retranscription.rs` |
| Editor rico do resumo (BlockNote) | `frontend/src/components/AISummary/BlockNoteSummaryView.tsx` → `frontend/src/components/BlockNoteEditor/Editor.tsx` |

> BlockNote é usado **apenas para renderizar/editar o resumo de IA**. Não existe feature de
> "notas de reunião" entregue — ver *Orphan Schema Constructs* abaixo.

## Key Components

O produto suportado é **um único app desktop Tauri** com três camadas dentro do mesmo processo
(mais um processo filho para o LLM embutido):

1. **UI Next.js/React** (`frontend/src/`) — App Router exportado estaticamente
   (`output: 'export'` em `frontend/next.config.js`), servido pelo webview do Tauri.
2. **Core Rust** (`frontend/src-tauri/src/`) — crate `app_lib`; concentra áudio,
   transcrição, banco, provedores LLM, notificações, bandeja e telemetria.
3. **Engines de inferência** — `whisper-rs` (whisper.cpp) e ONNX Runtime (`ort`) para Parakeet,
   linkados no mesmo binário; o LLM de resumo roda fora, como sidecar.
4. **Sidecar `llama-helper`** — binário separado (`llama-cpp-2`) declarado em
   `bundle.externalBin` do `tauri.conf.json`, falado via stdin/stdout JSON
   (`frontend/src-tauri/src/summary/summary_engine/sidecar.rs`).

## Entry Points

| Camada | Arquivo | Papel |
| --- | --- | --- |
| Binário Tauri | `frontend/src-tauri/src/main.rs` | 16 linhas; chama `app_lib::run()` |
| Bootstrap do core | `frontend/src-tauri/src/lib.rs` | plugins, `setup()`, `invoke_handler!` com ~150 comandos, cleanup no `RunEvent::Exit` |
| Build script | `frontend/src-tauri/build.rs` | detecta GPU, baixa/empacota o binário do FFmpeg, chama `tauri_build::build()` |
| Layout React | `frontend/src/app/layout.tsx` | monta todos os providers (Sidebar, Recording, Transcript, Config, Onboarding, Analytics, Update…) |
| Tela principal | `frontend/src/app/page.tsx` | interface de gravação |
| Sidecar LLM | `llama-helper/src/main.rs` | loop de requisições GGUF via stdio |
| Workspace Cargo | `Cargo.toml` (raiz) | membros: `frontend/src-tauri`, `llama-helper` |

## Repository Layout

```
Cargo.toml                    # workspace Rust (2 membros)
frontend/                     # o aplicativo
  package.json                # scripts pnpm, versão 0.4.0
  next.config.js              # output: 'export', aliases ProseMirror
  clean_run.sh clean_build.sh build-gpu.sh dev-gpu.sh package-app.sh
  clean_run_windows.bat clean_build_windows.bat build-gpu.bat dev-gpu.bat
  scripts/                    # tauri-auto.js, auto-detect-gpu.js, load-env.ps1
  src/                        # Next.js: app/ components/ contexts/ hooks/ services/ lib/ types/
  src-tauri/                  # core Rust (crate app_lib)
    src/                      # audio/ whisper_engine/ parakeet_engine/ summary/ database/
                              # anthropic/ groq/ ollama/ openai/ openrouter/ analytics/ api/
                              # notifications/ console_utils/ + lib.rs main.rs state.rs …
    migrations/               # 10 migrations SQL versionadas
    templates/                # 6 templates JSON de resumo + README.md
    tauri.conf.json           # CSP, capabilities, bundle, updater
  tests/lib/                  # 3 arquivos de teste JS/TS
llama-helper/                 # crate do sidecar LLM (llama-cpp-2)
scripts/                      # verify-unit.sh + utilitários de release/manifest
docs/                         # documentação e capturas do produto
.github/workflows/            # 8 workflows (todos workflow_dispatch/workflow_call)
.context/                     # este contexto (DevFlow + dotcontext)
backend/                      # ARQUIVO LEGADO — não suportado
```

## Technology Stack

- **Desktop**: Tauri 2.6.2 (`tauri`, plugins `fs`, `dialog`, `store`, `notification`,
  `updater`, `process`, `single-instance`) sobre Rust edition 2021, `rust-version = 1.77`.
- **UI**: Next.js 14.2, React 18, TypeScript 5.7, Tailwind 3.4 + shadcn/ui (`components.json`,
  estilo `new-york`), Radix UI, BlockNote 0.36, Remirror/TipTap, `@tanstack/react-virtual`,
  `framer-motion`, `sonner`, `zod` + `react-hook-form`.
- **Áudio**: `cpal` 0.15.3 (fork patched no `[patch.crates-io]`), `silero_rs` (VAD),
  `nnnoiseless` (RNNoise), `ebur128` (normalização EBU R128), `rubato` (resample),
  `ringbuf`, `symphonia` (decode), `ffmpeg-sidecar`, `cidre` (Core Audio no macOS).
- **Transcrição**: `whisper-rs` 0.13.2 (`raw-api`) e `ort` 2.0.0-rc.10 (ONNX Runtime/Parakeet).
- **Persistência**: `sqlx` 0.8 com SQLite (`runtime-tokio`), migrations embutidas via `sqlx::migrate!`.
- **LLM**: sidecar `llama-cpp-2` 0.1.146 + clientes HTTP `reqwest` para Ollama, Claude, Groq,
  OpenAI, OpenRouter e endpoints OpenAI-compatíveis.
- **Telemetria**: `posthog-rs` 0.3.7, desabilitada por padrão e com sanitização de campos sensíveis.

## Legacy And Unsupported Areas

- **`backend/`** — Python/FastAPI + Docker + whisper-server standalone. Está **arquivado
  e não é suportado**: não é dependência do app, seus endpoints não são a API atual e o CORS
  aberto daquele serviço é contexto histórico, nunca uma API de produção. Não adicione código lá.
- **Código morto dentro do core Rust** (presente no repositório, não compilado ou não referenciado):
  `frontend/src-tauri/src/lib_old_complex.rs`, `frontend/src-tauri/src/audio_v2/`
  (não existe `pub mod audio_v2;` em `lib.rs`), `audio/core-old.rs`,
  `audio/recording_saver_old.rs`, `audio/recording_commands.rs.backup`.
  Trate como histórico; não estenda.
- **Documentação obsoleta na raiz** — não trate como fonte:
  `CLAUDE.md` linka `AUDIO_MODULARIZATION_PLAN.md`, que **não existe** no repositório;
  `AGENTS.md` descreve um projeto npm/Jest com `dist/` que **não é este** (scaffold genérico
  não adaptado). `CLAUDE.md` também descreve a captura de microfone e o ducking por RMS de
  forma desatualizada — ver [`architecture.md`](./architecture.md).

### Orphan Schema Constructs

Migrations criaram estruturas que **não têm nenhum consumidor** — nem em Rust, nem no
frontend. Verificado por busca em `frontend/src-tauri/src` e `frontend/src`:

| Construção | Migration | Situação |
| --- | --- | --- |
| Coluna `settings.geminiApiKey` | `20251229000000_add_gemini_api_key.sql` | `LLMProvider` (`summary/llm_client.rs`) não tem variante Gemini; `frontend/src/contexts/ConfigContext.tsx:116` diz "Gemini omitted for now" |
| Tabela `meeting_notes` (+ índice) | `20251223000000_add_meeting_notes.sql` | zero referências a `meeting_notes`/`notes_markdown`/`notes_json` no código. `frontend/src/app/notes/[id]/page.tsx` é uma página de demonstração com dados fixos ("This would normally come from your database") |
| Tabela `licensing` e coluna `grace_period` | `20251105120000`, `20251110000000` | zero referências a `licensing`/`encrypted_key`/`signature_hash` em Rust |
| Coluna `transcripts.speaker` | `20251110000001_add_speaker_field.sql` | nunca lida nem escrita pela camada de banco; o pipeline mixa mic+sistema antes de transcrever |

Trate como dívida de schema: o banco aceita, mas nada consome. Não documente como feature.

## First Steps Checklist

1. `git remote -v` — confirme `origin` = `NEXUZ-SYS/meetily` e `upstream` = `Zackriya-Solutions/meetily`.
2. Instale os pré-requisitos da plataforma (Rust ≥ 1.77, Node + pnpm, `cmake`; no Linux
   também `llvm`/`libomp`; no Windows Visual Studio Build Tools com workload C++).
3. `cd frontend && pnpm install`.
4. `pnpm run tauri:dev` — o wrapper `frontend/scripts/tauri-auto.js` detecta a GPU
   (`frontend/scripts/auto-detect-gpu.js`) e injeta a feature correta do Cargo automaticamente.
5. Baixe um modelo de transcrição pela própria UI (gerenciador de modelos) — eles vão para
   `<app_data_dir>/models/`, criada por `whisper_engine::commands::set_models_directory`.
6. Rode a verificação unitária: `bash scripts/verify-unit.sh` (equivale a
   `cd frontend/src-tauri && cargo test`).
7. Para depurar áudio: `RUST_LOG=app_lib::audio=debug ./clean_run.sh debug` dentro de `frontend/`.

## Where To Go Next

- Arquitetura e decisões: [`architecture.md`](./architecture.md)
- Caminho do dado, evento a evento: [`data-flow.md`](./data-flow.md)
- Branches, comandos e CI: [`development-workflow.md`](./development-workflow.md)
- Estado real dos testes: [`testing-strategy.md`](./testing-strategy.md)
- Chaves, permissões e superfície de ataque: [`security.md`](./security.md)
- Toolchain e scripts: [`tooling.md`](./tooling.md)
- Vocabulário do domínio: [`glossary.md`](./glossary.md)
