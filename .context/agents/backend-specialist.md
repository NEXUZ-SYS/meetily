---
type: agent
name: Backend Specialist
description: Design and implement server-side architecture
agentType: backend-specialist
phases: [P, E]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---

## Mission

Implementar e manter o **core Rust/Tauri** em `frontend/src-tauri/` — o "backend" real deste produto. Isso cobre captura e processamento de áudio, transcrição local, orquestração de sumarização, persistência SQLite, integração com provedores de LLM e toda a superfície de comandos e eventos que o frontend Next.js consome.

O diretório `backend/` (Python/FastAPI, Docker, whisper-server standalone) é **arquivo legado e não suportado**: não implemente nada lá, não documente seus endpoints como API atual e não o cite como dependência.

## Responsibilities

- Escrever e registrar comandos `#[tauri::command]`, mantendo `frontend/src-tauri/src/lib.rs` como registro único da superfície IPC.
- Emitir eventos para o frontend com payloads `Serialize + Clone` estáveis.
- Manter o pipeline de áudio (`audio/pipeline.rs`), o gerenciamento de sessão (`audio/recording_manager.rs`) e a escrita de arquivos (`audio/recording_saver.rs`, `audio/incremental_saver.rs`).
- Implementar e evoluir os motores de transcrição por trás de `trait TranscriptionProvider`.
- Implementar a camada de sumarização: chunking, detecção de idioma, cliente LLM multi-provedor e modelo embutido via sidecar.
- Consumir os repositórios de `database/repositories/` sem escrever SQL solto em código de comando.
- Garantir que cada caminho funcione nos três SOs, com `#[cfg(target_os = ...)]` onde a divergência é real.

## Best Practices

- **Comandos retornam `Result<T, String>`; a lógica interna usa `anyhow::Result`.** Converta na fronteira, com `.map_err(|e| e.to_string())` ou uma mensagem amigável — o frontend mostra essa string ao usuário.
- **Comandos que precisam do app são genéricos**: `async fn meu_comando<R: Runtime>(app: AppHandle<R>, ...)`. Todos os comandos existentes de gravação e API seguem esse formato.
- **Registrar no `invoke_handler` é obrigatório e silencioso quando esquecido.** Um comando não registrado só falha em runtime, com "command not found" no console do webview.
- **Logging de hot path usa `perf_debug!`/`perf_trace!`** (definidos e re-exportados em `lib.rs` como `pub(crate) use`). Fora do hot path, `log::info!`/`log::warn!`/`log::error!` com contexto de módulo suficiente para diagnóstico.
- **Nunca bloquear dentro do callback do `cpal`.** `AudioCapture::process_audio_data` roda no thread de áudio: sem `.await`, sem I/O de arquivo, sem lock contencioso.
- **Trabalho longo vai para `tauri::async_runtime::spawn`.** É o padrão do `setup()` (inicialização de Whisper, Parakeet, ModelManager e notificações) e do `SummaryService::process_transcript_background`.
- **Nomenclatura de áudio é "microphone" e "system"** — nunca "input"/"output" em nomes de parâmetro, campo ou evento.
- **Caminhos vêm das APIs de path do Tauri** (`app.path().app_data_dir()`, `resource_dir()`, `downloadDir`). Nada de caminho hardcoded.
- **Recursos precisam de shutdown explícito.** O handler de `RunEvent::Exit` já faz `db_manager.cleanup()` (checkpoint do WAL) e `summary::summary_engine::force_shutdown_sidecar()`; qualquer recurso novo de processo/arquivo precisa entrar nesse mesmo caminho.

## Key Project Resources

- `CLAUDE.md` — seções "Adding a New Tauri Command", "Thread Safety and Async Boundaries" e "Performance Optimization Guidelines".
- `.context/skills/api-design/SKILL.md` — desenho da superfície de comandos e eventos.
- `.context/skills/refactoring/SKILL.md` — usar antes de mexer em módulos grandes como `audio/recording_commands.rs` ou `api/api.rs`.
- `.context/skills/test-generation/SKILL.md` — testes `#[cfg(test)]` inline, que é o padrão do repositório.
- `docs/GPU_ACCELERATION.md` — comportamento esperado de aceleração e fallback.
- `.context/.devflow.yaml` — sinal de verificação: `bash scripts/verify-unit.sh`.

## Repository Starting Points

| Caminho | Conteúdo |
| --- | --- |
| `frontend/src-tauri/src/lib.rs` | `run()`, `setup()`, `invoke_handler`, macros de logging, comandos de gravação de topo. |
| `frontend/src-tauri/src/audio/` | 30+ módulos: pipeline, VAD, captura, dispositivos, gravação, import, retranscrição. |
| `frontend/src-tauri/src/audio/recording_commands.rs` | Comandos de pause/resume/estado, histórico de transcrição, eventos de dispositivo. |
| `frontend/src-tauri/src/audio/transcription/` | `provider.rs` (trait), `engine.rs` (seleção), `worker.rs` (task), providers Whisper/Parakeet. |
| `frontend/src-tauri/src/whisper_engine/` | Engine, comandos, aceleração, monitor de sistema, processamento paralelo. |
| `frontend/src-tauri/src/parakeet_engine/` | Engine ONNX (`ort`), comandos e modelo. |
| `frontend/src-tauri/src/summary/` | Serviço, processador, cliente LLM, templates, engine embutido. |
| `frontend/src-tauri/src/api/api.rs` | Comandos `api_*` de reuniões, transcrições, perfil e configuração de modelo. |
| `frontend/src-tauri/src/database/` | Manager, models, repositórios e comandos de import/inicialização. |
| `frontend/src-tauri/src/{ollama,openai,anthropic,groq,openrouter}/` | Listagem de modelos e integração por provedor. |
| `frontend/src-tauri/src/notifications/` | Manager, settings, DND por sistema e comandos. |
| `frontend/src-tauri/src/onboarding.rs` | Status de onboarding persistido e seus quatro comandos. |
| `llama-helper/src/` | Sidecar de inferência local (crate separado do workspace). |

## Key Files

- `frontend/src-tauri/src/lib.rs` — entrada, `setup()` e registro completo dos comandos.
- `frontend/src-tauri/src/state.rs` — `AppState` (hoje só `db_manager`).
- `frontend/src-tauri/src/config.rs` — `DEFAULT_WHISPER_MODEL` (`large-v3-turbo`), `DEFAULT_PARAKEET_MODEL` (`parakeet-tdt-0.6b-v3-int8`), `WHISPER_MODEL_CATALOG`.
- `frontend/src-tauri/src/audio/pipeline.rs` — `AudioCapture`, `AudioPipeline`, `AudioPipelineManager`.
- `frontend/src-tauri/src/audio/recording_manager.rs` — `RecordingManager` e `StreamManagerType`.
- `frontend/src-tauri/src/audio/recording_state.rs` — `RecordingState`, `AudioChunk`, `ProcessedAudioChunk`, `AudioError`, `RecordingStats`.
- `frontend/src-tauri/src/audio/recording_saver.rs` — `RecordingSaver`, `MeetingMetadata`, `TranscriptSegment`, `DeviceInfo`.
- `frontend/src-tauri/src/audio/incremental_saver.rs` — `IncrementalAudioSaver` e os três comandos de recuperação de checkpoint.
- `frontend/src-tauri/src/audio/vad.rs` — `ContinuousVadProcessor`, `SpeechSegment`, `extract_speech_16k`.
- `frontend/src-tauri/src/audio/transcription/worker.rs` — `start_transcription_task`, `TranscriptUpdate`, `reset_speech_detected_flag`.
- `frontend/src-tauri/src/whisper_engine/whisper_engine.rs` — `WhisperEngine::load_model`, `transcribe_audio`, `transcribe_audio_with_confidence`.
- `frontend/src-tauri/src/summary/service.rs` — `SummaryService::process_transcript_background`.
- `frontend/src-tauri/src/summary/llm_client.rs` — `LLMProvider`, `generate_summary`, tipos de request/response.
- `frontend/src-tauri/src/summary/processor.rs` — `chunk_text`, `rough_token_count`, `generate_meeting_summary`, `clean_llm_markdown_output`.
- `frontend/src-tauri/src/database/manager.rs` — `DatabaseManager` e `with_transaction`.
- `frontend/src-tauri/src/audio/permissions.rs` — permissões de gravação de tela e áudio de sistema (macOS).
- `scripts/verify-unit.sh` — wrapper de `cargo test` usado pelo DevFlow.

## Architecture Context

**Fluxo de gravação.** `start_recording` / `start_recording_with_devices_and_meeting` (em `lib.rs`) delegam ao `RecordingManager`, que sobe os streams via `AudioStreamManager` (`audio/stream.rs`) — microfone por `AudioStream`, áudio de sistema por `audio/capture/system.rs` e, no macOS, `audio/capture/core_audio.rs` — e o `AudioPipelineManager`. Atenção: `audio/capture/microphone.rs` é um stub com `TODO`, não a implementação real. O pipeline bifurca: mixagem profissional para `RecordingSaver` e VAD para o worker de transcrição. O worker emite `transcript-update` a cada segmento com `TranscriptUpdate` (texto, `source`, `sequence_id`, `confidence`, `audio_start_time`, `audio_end_time`, `duration`).

**Fluxo de sumarização.** `summary::commands::api_process_transcript` inicia o `SummaryService`, que registra estado em `summary_processes` (via `SummaryProcessesRepository::create_or_reset_process`), faz chunking em `processor.rs`, chama o provedor via `LLMProvider` e conclui com `update_process_completed` ou `update_process_failed`. `api_cancel_summary` fecha pelo caminho `update_process_cancelled`.

**Inicialização.** O `setup()` de `lib.rs` dispara, em paralelo e sem bloquear a janela: notificações, `whisper_init`, `parakeet_init` e `init_model_manager_at_startup`. Já o banco é inicializado com `block_on` — é dependência dura. `set_bundled_templates_dir` aponta para `resource_dir()/templates`, populado pelo `resources` do `tauri.conf.json`.

**Encerramento.** A janela principal não fecha o app: `on_window_event` intercepta `CloseRequested` da janela `main` e esconde para a bandeja (`tray.rs`). O encerramento real passa por `RunEvent::Exit`, que faz cleanup de banco e sidecar.

**Eventos emitidos pelo core (verificados no código).** `transcript-update`, `transcription-started`, `transcription-progress`, `transcription-complete`, `transcription-error`, `transcription-warning`, `transcription-queue-complete`, `transcript-error`, `speech-detected`, `first-audio-detected`, `audio-levels`, `audio-status`, `chunk-drop-warning`, `recording-started`, `recording-startup-progress`, `recording-saved`, `recording-stop-complete`, `recording-error`, `microphone-recovered`, `system-audio-started`, `system-audio-stopped`, `model-download-progress`, `model-download-complete`, `model-download-error`, `first-launch-detected`, `database-initialized`.

## Key Symbols for This Agent

| Símbolo | Arquivo | Uso |
| --- | --- | --- |
| `start_recording` / `stop_recording` / `is_recording` / `get_transcription_status` | `src/lib.rs` | Comandos de topo; modelo de assinatura genérica `<R: Runtime>`. |
| `RecordingArgs` / `TranscriptionStatus` | `src/lib.rs` | Structs de entrada/saída de comando. |
| `RecordingManager::start_recording` / `stop_recording` / `pause_recording` / `resume_recording` | `src/audio/recording_manager.rs` | API de sessão de gravação. |
| `RecordingManager::add_transcript_segment` / `get_transcript_segments` | `src/audio/recording_manager.rs` | Buffer de transcrição usado na recuperação de reload. |
| `AudioPipelineManager::start` / `stop` / `force_flush_and_stop` | `src/audio/pipeline.rs` | Ciclo do pipeline; `force_flush_and_stop` evita perda do último chunk. |
| `IncrementalAudioSaver::add_chunk` / `finalize` | `src/audio/incremental_saver.rs` | Checkpointing de áudio para recuperação após crash. |
| `recover_audio_from_checkpoints` / `has_audio_checkpoints` / `cleanup_checkpoints` | `src/audio/incremental_saver.rs` | Comandos de recuperação. |
| `start_transcription_task` | `src/audio/transcription/worker.rs` | Task que consome `AudioChunk` e emite `transcript-update`. |
| `get_or_init_transcription_engine` / `validate_transcription_model_ready` | `src/audio/transcription/engine.rs` | Ponto de entrada para obter o motor ativo. |
| `TranscriptionProvider` (trait) / `TranscriptResult` / `TranscriptionError` | `src/audio/transcription/provider.rs` | Contrato para novos motores. |
| `WhisperEngine::load_model` / `transcribe_audio_with_confidence` | `src/whisper_engine/whisper_engine.rs` | Carga e inferência; modelo fica cacheado. |
| `whisper_context_acceleration_for` | `src/whisper_engine/acceleration.rs` | Determina a aceleração efetiva para reportar à UI. |
| `SummaryService::process_transcript_background` | `src/summary/service.rs` | Orquestração assíncrona da sumarização. |
| `LLMProvider` / `generate_summary` | `src/summary/llm_client.rs` | Roteamento multi-provedor. |
| `MeetingsRepository` / `TranscriptsRepository` / `SummaryProcessesRepository` / `SettingsRepository` / `TranscriptChunksRepository` | `src/database/repositories/` | Toda leitura e escrita de dados passa por aqui. |
| `DatabaseManager::with_transaction` | `src/database/manager.rs` | Escritas multi-tabela. |
| `check_screen_recording_permission` / `trigger_system_audio_permission` | `src/audio/permissions.rs` | Gates de permissão do macOS. |
| `AudioDeviceMonitor` / `DeviceEvent` | `src/audio/device_monitor.rs` | Desconexão e reconexão de Bluetooth/AirPods. |

## Documentation Touchpoints

- `CLAUDE.md` — atualizar a lista de comandos/eventos citados e os gotchas quando um contrato novo entra.
- `docs/architecture.md` — quando um subsistema ganha ou perde responsabilidade.
- Doc-comments `///` nos itens públicos de `audio/`, `summary/` e `database/` — é onde o "porquê" mora hoje (ver `config.rs` e `incremental_saver.rs` como referência de qualidade).
- `frontend/src/types/index.ts` e `frontend/src/services/*.ts` — o espelho TypeScript dos payloads Rust; mudou o payload, mudou aqui.
- `BLUETOOTH_PLAYBACK_NOTICE.md` — se alterar taxa de amostragem, mixagem ou escrita de WAV.

## Collaboration Checklist

- [ ] Comando novo declarado com `#[tauri::command]` **e** adicionado ao `tauri::generate_handler![...]` em `frontend/src-tauri/src/lib.rs`.
- [ ] Payload de evento novo com `#[derive(Serialize, Clone)]` e nome em kebab-case coerente com os existentes.
- [ ] Erros convertidos para `String` na fronteira do comando, com mensagem que faça sentido para o usuário final.
- [ ] Nenhum `.await`, alocação pesada ou `log::info!` dentro do callback de `cpal` — usar `perf_debug!`/`perf_trace!`.
- [ ] Caminhos obtidos via API do Tauri; nenhum path hardcoded.
- [ ] Divergência de plataforma isolada em `#[cfg(target_os = ...)]`; conferir `audio/devices/platform/{windows,macos,linux}.rs`.
- [ ] Recurso de longa duração (processo, arquivo, pool) coberto pelo cleanup de `RunEvent::Exit`.
- [ ] Teste `#[cfg(test)]` inline adicionado no próprio módulo quando a lógica é pura (é o padrão usado em `audio/vad.rs`, `summary/processor.rs`, `whisper_engine/acceleration.rs`).
- [ ] `cd frontend/src-tauri && cargo check` limpo.
- [ ] `bash scripts/verify-unit.sh` verde.
- [ ] Consumidor no frontend atualizado (`frontend/src/services/`, hook ou context) — o contrato IPC não é verificado pelo compilador.

## Hand-off Notes

- **Para `frontend-specialist`**: entregue o nome exato do comando, a assinatura dos argumentos (nomes em `snake_case` como o Rust espera), o tipo de retorno em TypeScript e a lista de eventos com o shape do payload. Diga também qual serviço de `frontend/src/services/` deve encapsular a chamada.
- **Para `database-specialist`**: entregue os campos novos e as consultas necessárias; deixe que ele escreva a migration e o método de repositório.
- **Para `test-writer`**: aponte quais funções são puras (candidatas a `#[cfg(test)]` inline) e quais dependem de `AppHandle` ou de hardware de áudio (não testáveis em CI hoje).
- **Para `code-reviewer`**: sinalize explicitamente se o PR toca hot path de áudio, contrato IPC ou caminho de shutdown — são as três áreas onde regressão é silenciosa.
- **Para `devops-specialist`**: avise se a mudança adiciona dependência nativa, sidecar ou feature do Cargo.
- **Recebe de**: `architect-specialist` (fronteira e contrato já decididos), `bug-fixer` (reprodução e causa raiz), `feature-developer` (spec da história).
