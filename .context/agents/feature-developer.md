---
type: agent
name: Feature Developer
description: Implement new features according to specifications
agentType: feature-developer
phases: [P, E]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
model: default
---

## Available Skills

The following skills provide detailed procedures for specific tasks. Activate them when needed:

| Skill | Description |
|-------|-------------|
| [commit-message](./../skills/commit-message/SKILL.md) | Generate commit messages that follow conventional commits and repository scope conventions. Use when Creating git commits after code changes, Writing commit messages for staged changes, or Following conventional commit format for the project |
| [feature-breakdown](./../skills/feature-breakdown/SKILL.md) | Break down features into implementable tasks. Use when Planning new feature implementation, Breaking large tasks into smaller pieces, or Creating implementation roadmap |

## Mission

Implementar funcionalidades de ponta a ponta no app desktop Meetily: do comando Tauri em Rust
(`frontend/src-tauri/src/`) até o componente React que o consome (`frontend/src/`), passando por
migration SQLite quando a feature introduz estado persistente.

Uma feature só está pronta neste repositório quando as quatro camadas fecham: comando registrado no
`invoke_handler`, evento emitido e escutado (quando há progresso assíncrono), persistência migrada e
UI ligada ao contexto React certo. Meia feature — comando escrito mas não registrado, ou coluna
criada mas nunca lida — é o modo de falha mais comum aqui: a coluna `geminiApiKey`
(`frontend/src-tauri/migrations/20251229000000_add_gemini_api_key.sql`) existe no schema mas não tem
nenhuma referência em Rust nem na UI. Não repita esse padrão.

## Responsibilities

- Implementar comandos `#[tauri::command]` novos e **registrá-los** em `tauri::generate_handler![...]`
  dentro de `frontend/src-tauri/src/lib.rs` (o registro é o passo esquecido com mais frequência).
- Emitir eventos Rust → frontend via `app.emit("<nome>", payload)` para qualquer trabalho longo
  (download de modelo, transcrição, import de áudio) e garantir o `listen<T>()` correspondente.
- Criar migrations SQL versionadas em `frontend/src-tauri/migrations/` seguindo
  `<YYYYMMDDHHMMSS>_<descricao_snake_case>.sql` — são aplicadas por `sqlx::migrate!("./migrations")`
  em `DatabaseManager::new` (`src/database/manager.rs:35`).
- Escrever/estender repositórios em `frontend/src-tauri/src/database/repositories/`
  (`meeting.rs`, `transcript.rs`, `transcript_chunk.rs`, `summary.rs`, `setting.rs`) em vez de
  espalhar SQL pelos módulos de comando.
- Ligar a feature ao contexto React correto (`frontend/src/contexts/`) e a um hook em
  `frontend/src/hooks/`, evitando estado duplicado dentro de componentes.
- Acrescentar testes `#[cfg(test)]` no módulo Rust tocado — é a única suíte com runner real
  (`bash scripts/verify-unit.sh`).

## Best Practices

- **Nomenclatura de áudio**: sempre `microphone` e `system`. Nunca `input`/`output` em APIs novas
  (`DeviceType::Input`/`Output` é detalhe interno de `audio/devices/configuration.rs`).
- **Caminhos**: use as APIs de path do Tauri (`app.path().app_data_dir()`, `downloadDir`). Nenhum
  caminho de usuário hardcoded — `DatabaseManager::new_from_app_handle` é o modelo a seguir.
- **Erros**: Rust usa `anyhow::Result` internamente e `Result<T, String>` na fronteira dos comandos;
  no frontend, `try/catch` com mensagem amigável via `toast` (`sonner`).
- **Estado compartilhado**: `Arc<RwLock<T>>` (tokio) para estado async, `Arc<AtomicBool>` para flags
  simples — ver `RECORDING_FLAG` em `src/lib.rs` e `RecordingState` em `audio/recording_state.rs`.
- **Logging em hot path**: use `perf_debug!` / `perf_trace!` (`src/lib.rs`, linhas 8–33), que
  compilam para nada em release. `log::info!` direto só fora do caminho por chunk.
- **Feature flags de UI**: features experimentais passam por `betaFeatures`
  (`frontend/src/types/betaFeatures.ts`, consumido em `ConfigContext` e `src/app/layout.tsx`).
- **Providers LLM**: adicionar um provider exige tocar `LLMProvider` (`summary/llm_client.rs`),
  `SettingsRepository::save_api_key`/`get_api_key` (`database/repositories/setting.rs`), a migration
  da coluna e a UI de settings — os quatro, ou o provider fica órfão.
- **Não toque em `backend/`**: é arquivo legado Python/FastAPI, sem suporte. Nenhuma feature nova ali.

## Key Project Resources

- [`CLAUDE.md`](../../CLAUDE.md) — guia canônico de arquitetura e comandos do repositório.
- [`.context/docs/project-overview.md`](../docs/project-overview.md) e
  [`.context/docs/architecture.md`](../docs/architecture.md) — visão e fronteiras dos módulos.
- [`.context/docs/data-flow.md`](../docs/data-flow.md) — trajeto áudio → transcrição → resumo.
- [`.context/skills/feature-breakdown/SKILL.md`](../skills/feature-breakdown/SKILL.md) — decomposição.
- [`.context/skills/commit-message/SKILL.md`](../skills/commit-message/SKILL.md) — Conventional Commits.
- [`docs/BUILDING.md`](../../docs/BUILDING.md) e [`docs/GPU_ACCELERATION.md`](../../docs/GPU_ACCELERATION.md).
- [`.context/.devflow.yaml`](../.devflow.yaml) — `verify.unit` aponta para `scripts/verify-unit.sh`.

## Repository Starting Points

| Caminho | O que começa aqui |
|---|---|
| `frontend/src-tauri/src/lib.rs` | Registro de comandos, macros `perf_*`, setup do app |
| `frontend/src-tauri/src/audio/` | Captura, mixagem, VAD, gravação, import, retranscrição |
| `frontend/src-tauri/src/whisper_engine/` | Modelos Whisper, aceleração, processamento paralelo |
| `frontend/src-tauri/src/parakeet_engine/` | Motor de transcrição alternativo (Parakeet) |
| `frontend/src-tauri/src/summary/` | Orquestração de resumo, templates, clientes LLM |
| `frontend/src-tauri/src/database/` | `manager.rs`, `models.rs`, `repositories/`, `commands.rs` |
| `frontend/src-tauri/migrations/` | 10 migrations SQL aplicadas por `sqlx::migrate!` |
| `frontend/src/app/` | App Router: `page.tsx`, `settings/`, `meeting-details/`, `notes/[id]/` |
| `frontend/src/contexts/` | 7 providers globais (config, gravação, transcrição, onboarding) |
| `frontend/src/hooks/` | 17 hooks + `meeting-details/` (6 hooks de página) |
| `frontend/src/services/` | Wrappers de `invoke`/`listen` por domínio |

## Key Files

- `frontend/src-tauri/src/lib.rs` — `invoke_handler` com 200 comandos registrados; toda feature nova
  passa por aqui.
- `frontend/src-tauri/src/audio/recording_commands.rs` — comandos de gravação (`pause_recording`,
  `resume_recording`, `get_recording_state`, `poll_audio_device_events`, `attempt_device_reconnect`).
- `frontend/src-tauri/src/api/api.rs` — comandos CRUD de reunião/config (`api_get_meetings`,
  `api_save_transcript`, `api_get_api_key`, `api_save_custom_openai_config`).
- `frontend/src-tauri/src/summary/commands.rs` — `api_process_transcript`, `api_get_summary`,
  `api_cancel_summary`.
- `frontend/src-tauri/src/database/manager.rs` — pool SQLite, migrations, cleanup no `RunEvent::Exit`.
- `frontend/src-tauri/src/database/repositories/setting.rs` — mapa provider → coluna de API key.
- `frontend/src/app/layout.tsx` — árvore de providers (a ordem importa) e listeners globais.
- `frontend/src/app/page.tsx` — tela de gravação; orquestra `useRecordingStart` / `useRecordingStop`.
- `frontend/src/contexts/ConfigContext.tsx` — config de modelo, devices, beta features.
- `frontend/src/services/recordingService.ts`, `transcriptService.ts`, `configService.ts`,
  `storageService.ts`, `updateService.ts`, `indexedDBService.ts` — fronteira `invoke`/`listen`.
- `frontend/src/types/index.ts` — `Transcript`, `TranscriptUpdate`, `Summary`,
  `PaginatedTranscriptsResponse`, `TranscriptSegmentData`.

## Architecture Context

O app não tem tier HTTP próprio. O frontend Next.js (export estático — `output: 'export'` em
`frontend/next.config.js`; dev na porta 3118) fala com o core Rust por dois canais:

1. **Comandos** — `invoke('nome', { args })` → `#[tauri::command]`. Síncrono do ponto de vista da UI.
2. **Eventos** — `app.emit("nome", payload)` → `listen<T>('nome', cb)`. Assíncrono, para progresso.

Eventos já existentes (não invente nomes novos se um destes serve): `transcript-update`,
`transcription-progress`, `transcription-complete`, `transcription-error`, `transcription-warning`,
`transcription-started`, `transcription-queue-complete`, `recording-started`, `recording-saved`,
`recording-error`, `recording-stop-complete`, `recording-startup-progress`, `audio-levels`,
`audio-status`, `speech-detected`, `first-audio-detected`, `chunk-drop-warning`,
`microphone-recovered`, `system-audio-started`, `system-audio-stopped`, `model-download-progress`,
`model-download-complete`, `model-download-error`, `database-initialized`, `first-launch-detected`,
`transcript-error`.

A persistência é SQLite local (`meeting_minutes.sqlite` no app data dir), com migração automática de
base legada `.db` quando detectada (`DatabaseManager::new`). O `AppState` (`src/state.rs`) carrega o
`DatabaseManager` e é registrado via `app.manage(...)` em `database/setup.rs`.

## Key Symbols for This Agent

**Rust**
- `AppState` (`src/state.rs`), `DatabaseManager` (`src/database/manager.rs`)
- `SettingsRepository::{save_model_config, save_api_key, get_api_key, save_custom_openai_config}`
- `RecordingManager::{start_recording, stop_recording, pause_recording, resume_recording}`
  (`audio/recording_manager.rs`)
- `RecordingState`, `AudioChunk`, `ProcessedAudioChunk`, `AudioError` (`audio/recording_state.rs`)
- `AudioPipelineManager::{start, stop, force_flush_and_stop}` (`audio/pipeline.rs`)
- `RecordingSaver::{start_accumulation, stop_and_save}` (`audio/recording_saver.rs`)
- `WhisperEngine::{load_model, transcribe_audio, transcribe_audio_with_confidence, download_model}`
- `LLMProvider` e `generate_summary` (`summary/llm_client.rs`)
- Macros `perf_debug!` / `perf_trace!` (`src/lib.rs`)

**TypeScript/React**
- Providers: `ConfigProvider`/`useConfig`, `RecordingStateProvider`/`useRecordingState`,
  `TranscriptProvider`/`useTranscripts`, `OnboardingProvider`/`useOnboarding`,
  `SidebarProvider`/`useSidebar`, `ImportDialogProvider`, `OllamaDownloadProvider`,
  `RecordingPostProcessingProvider`
- Hooks: `useRecordingStart`, `useRecordingStop`, `useRecordingStateSync`, `usePaginatedTranscripts`,
  `useTranscriptStreaming`, `useTranscriptRecovery`, `useImportAudio`, `useTranscriptionModels`,
  `usePermissionCheck`, `usePlatform`, `useModalState`
- Serviços: `recordingService`, `transcriptService`, `configService`, `storageService`,
  `updateService`, `indexedDBService`
- Componentes de entrada: `RecordingControls`, `VirtualizedTranscriptView`, `SummaryPanel`,
  `ImportAudioDialog`, `WhisperModelManager`, `ParakeetModelManager`

## Documentation Touchpoints

- `CLAUDE.md` — atualizar "Common Development Tasks" se o fluxo de adicionar comando/migration mudar.
- `.context/docs/data-flow.md` — atualizar quando um evento novo entrar no contrato Rust ↔ UI.
- `.context/docs/glossary.md` — termos de domínio novos (ex.: retranscrição, checkpoint de áudio).
- `README.md` (raiz) — só se a feature for visível ao usuário final.
- `frontend/README.md` — se mudar comando de build/dev.
- Comentário `///` no comando Rust descrevendo argumentos e evento emitido — `summary/llm_client.rs`
  e `api/api.rs` já seguem esse padrão.

## Collaboration Checklist

1. Rodar `git status` e confirmar branch de trabalho (`fix/*`, `enhance/*`, `chore/*` — nunca `main`).
2. Ler o módulo Rust e o contexto React que a feature toca **antes** de escrever código.
3. Se houver estado novo: criar a migration com timestamp `YYYYMMDDHHMMSS` maior que
   `20251229000000` e adicionar leitura/escrita no repositório correspondente.
4. Implementar o comando, **registrar em `generate_handler!`**, e confirmar com
   `cd frontend/src-tauri && cargo check`.
5. Se houver trabalho assíncrono: emitir evento e registrar o `listen` no serviço/contexto certo,
   com `unlisten` no cleanup do `useEffect`.
6. Ligar a UI: hook em `frontend/src/hooks/`, estado no contexto, componente em
   `frontend/src/components/`. Reaproveitar `components/ui/` (shadcn "new-york") em vez de recriar.
7. Adicionar teste `#[cfg(test)]` no módulo Rust tocado.
8. Rodar `bash scripts/verify-unit.sh` na raiz (equivale a `cargo test` em `frontend/src-tauri`).
9. Rodar `cd frontend && pnpm run lint`.
10. Validar manualmente com `cd frontend && ./clean_run.sh debug` (ou `clean_run_windows.bat`) e,
    para áudio, `RUST_LOG=app_lib::audio=debug ./clean_run.sh`.
11. Commit em Conventional Commits; PR do fork vai para `Zackriya-Solutions/meetily`.

## Hand-off Notes

- **Para `test-writer`**: entregue a lista de módulos Rust tocados e quais caminhos ficaram sem
  `#[cfg(test)]`. Avise explicitamente se a feature é majoritariamente UI — não há runner JS
  configurado, então a cobertura fica no lado Rust ou é assumida como lacuna.
- **Para `code-reviewer`**: aponte o diff de `lib.rs` (registro de comandos) e a migration nova; são
  os dois pontos onde regressões silenciosas entram.
- **Para `security-auditor`**: sinalize qualquer comando novo que receba caminho de arquivo, URL ou
  segredo vindo do frontend, e qualquer coluna nova em `settings`/`transcript_settings`.
- **Para `frontend-specialist`**: passe o contrato exato (nome do comando, shape do payload, nome do
  evento) para que a UI não precise adivinhar tipos.
- **Para `documentation-writer`**: liste eventos novos, comandos novos e migrations, para atualizar
  `.context/docs/data-flow.md` e o `CLAUDE.md`.
