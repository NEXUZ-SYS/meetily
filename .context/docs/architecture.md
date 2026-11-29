---
type: doc
name: architecture
description: System architecture, layers, patterns, and design decisions
category: architecture
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---

# Architecture

## Architectural Overview

Meetily é um app Tauri 2 de processo único, com um core Rust (`app_lib`) que faz todo o
trabalho pesado e uma UI Next.js exportada estaticamente rodando no webview. Não existe
tier HTTP entre UI e backend: a fronteira é o IPC do Tauri (comandos + eventos).

```
┌──────────────────────── processo Tauri ──────────────────────────┐
│  Webview (Next.js 14 static export, out/)                        │
│    layout.tsx → providers → components/hooks/services            │
│        │ invoke('cmd', args)            ▲ listen('event', cb)    │
│        ▼                                │                        │
│  Core Rust — crate app_lib (src-tauri/src/lib.rs)                │
│    audio/ ─ whisper_engine/ ─ parakeet_engine/                   │
│    summary/ ─ database/ ─ api/ ─ notifications/ ─ analytics/     │
│    anthropic/ groq/ ollama/ openai/ openrouter/                  │
└──────┬──────────────────────────────────┬────────────────────────┘
       │ stdio JSON                       │ HTTPS (opt-in)
       ▼                                  ▼
 llama-helper (sidecar GGUF)      provedores LLM remotos
```

O único processo filho é o **sidecar `llama-helper`** (`bundle.externalBin` em
`frontend/src-tauri/tauri.conf.json`), usado quando o provedor de resumo é `builtin-ai`.
O segundo binário externo empacotado é o `ffmpeg`, baixado em tempo de build por
`frontend/src-tauri/build.rs`.

## Rust Core Module Map

`frontend/src-tauri/src/lib.rs` declara os módulos de topo. Mapa por responsabilidade:

| Módulo | Responsabilidade | Arquivos-chave |
| --- | --- | --- |
| `audio/` | captura, mixagem, VAD, gravação, importação, retranscrição | `pipeline.rs`, `recording_manager.rs`, `recording_commands.rs`, `recording_saver.rs`, `incremental_saver.rs`, `vad.rs` |
| `audio/devices/` | descoberta e configuração de dispositivos, com `platform/` | `discovery.rs`, `microphone.rs`, `speakers.rs`, `configuration.rs`, `fallback.rs` |
| `audio/stream.rs` | **abertura e ciclo de vida real dos streams** (`AudioStream`, `AudioStreamManager`, `StreamBackend`) | `audio/stream.rs` |
| `audio/capture/` | captura de áudio do sistema e seleção de backend | `system.rs`, `core_audio.rs`, `backend_config.rs` |
| `audio/transcription/` | abstração de provedor + pool de workers | `provider.rs`, `whisper_provider.rs`, `parakeet_provider.rs`, `engine.rs`, `worker.rs` |
| `whisper_engine/` | carga de modelo, aceleração, processamento paralelo | `whisper_engine.rs`, `acceleration.rs`, `parallel_processor.rs`, `system_monitor.rs` |
| `parakeet_engine/` | inferência ONNX (encoder + decoder_joint) | `parakeet_engine.rs`, `model.rs`, `commands.rs` |
| `summary/` | orquestração de resumo, chunking, templates, idioma | `service.rs`, `processor.rs`, `llm_client.rs`, `language_detection.rs`, `templates/` |
| `summary/summary_engine/` | LLM local: gerência de modelos GGUF e sidecar | `model_manager.rs`, `sidecar.rs`, `client.rs`, `models.rs` |
| `database/` | pool SQLite, migrations, repositórios | `manager.rs`, `setup.rs`, `models.rs`, `repositories/` |
| `api/` | comandos CRUD de reunião/config expostos ao frontend | `api.rs` (~44 KB) |
| `anthropic/` `groq/` `ollama/` `openai/` `openrouter/` | listagem de modelos por provedor | um `.rs` por provedor |
| `analytics/` | telemetria PostHog opt-in + sanitização | `analytics.rs`, `commands.rs` |
| `notifications/` | permissões, DND, toasts nativos | `manager.rs`, `commands.rs`, `settings.rs`, `system.rs` |
| `onboarding.rs` `tray.rs` `console_utils/` `config.rs` `state.rs` | ciclo de vida do app | — |

## Audio Pipeline

O ponto mais delicado da arquitetura está em `frontend/src-tauri/src/audio/pipeline.rs`.
**A mixagem acontece antes da bifurcação**, não em paralelo a ela:

```
mic chunks ─┐
            ├─► AudioMixerRingBuffer (VecDeque por stream, zero-padding)
sys chunks ─┘            │
                         ▼  extract_window()
              ProfessionalAudioMixer::mix_window()
                         │  (soma + soft scaling proporcional)
                         ▼
                  sinal mixado único
                    │            │
       STEP 3 ──────┘            └────── STEP 4
   ContinuousVadProcessor       recording_sender_for_mixed
   (Silero, saída 16 kHz)       (48 kHz, WAV / checkpoints)
            │                              │
            ▼                              ▼
   transcription_sender            RecordingSaver / IncrementalAudioSaver
```

Fatos verificados no código (divergem de descrições mais antigas do repositório):

- `AudioMixerRingBuffer::new` usa `window_ms = 600.0`; `max_buffer_size = window * 8`.
  O comentário adjacente ainda diz "50ms" — **o comentário está desatualizado, o valor manda**.
- `ProfessionalAudioMixer` está documentado no próprio arquivo como
  *"Simple audio mixer without aggressive ducking"*: hoje ele **soma** mic + sistema e aplica
  *soft scaling* proporcional (`sum / sum.abs()` quando `|sum| > 1.0`) para evitar clipping.
  **Não há mais ducking por RMS ativo** no caminho principal; o nome da struct é herança.
- A normalização de loudness acontece **antes**, na captura, via EBU R128 (`ebur128`,
  alvo −23 LUFS) em `audio/audio_processing.rs`; por isso não há pós-ganho na mixagem.
- O VAD (`ContinuousVadProcessor`, `audio/vad.rs`) usa `silero_rs` fixado em 16 kHz e faz o
  resample internamente; `redemption_time` é 400 ms em todas as plataformas.
- Segmentos com menos de **800 amostras** (50 ms @ 16 kHz) são descartados antes de ir para
  o transcritor.
- O loop de `AudioPipeline::run` termina quando o canal fecha (não quando `is_recording`
  vira falso), para não perder chunks durante o shutdown. Chunks com
  `chunk_id >= u64::MAX - 10` são **sinais de flush**, não áudio.

> **Cuidado com `audio/capture/microphone.rs`**: é um stub de 162 bytes contendo apenas
> `// TODO: Extract microphone AudioStream logic from core.rs`. A captura de microfone
> **não está lá** — está em `audio/stream.rs` (`AudioStream::create` /
> `AudioStreamManager::start_streams`). O `CLAUDE.md` da raiz aponta para o arquivo errado;
> não replique o erro.

### System audio backends

`audio/capture/backend_config.rs` define `AudioCaptureBackend` com duas opções:
`ScreenCaptureKit` (via CPAL) e `CoreAudio` (aggregate device + tap via `cidre`, só macOS).
**O default no macOS é `CoreAudio`**; em Windows/Linux só existe o rótulo `screencapturekit`,
que na prática é o caminho CPAL/loopback. A escolha é trocável em runtime pelos comandos
`audio::recording_preferences::{get_available_audio_backends, set_audio_backend}`.

## Transcription Layer

`audio/transcription/` aplica **Strategy**: `TranscriptionProvider` é o trait,
`WhisperProvider` e `ParakeetProvider` são as implementações, `TranscriptionEngine`
é o enum que o worker despacha. O pool em `worker.rs` usa `NUM_WORKERS = 1`
deliberadamente — *serial processing ensures transcripts emit in chronological order*.

O limiar de confiança é dependente do provedor: `0.3` para Whisper/Provider, `0.0` para
Parakeet (que não devolve confiança). Resultados abaixo do limiar são descartados sem emitir.

Modelos Whisper são `ggml-{nome}.bin` baixados do repositório `ggerganov/whisper.cpp` no
Hugging Face; Parakeet usa dois grafos ONNX (`encoder-model`, `decoder_joint-model`), com
suporte a quantização int8. Ambos gravam em `<app_data_dir>/models/`.

## Summarization Layer

`summary/` é o exemplo mais claro de **Service Layer** no repositório:

- `commands.rs` — fronteira Tauri (`api_process_transcript`, `api_get_summary`, `api_cancel_summary`…).
- `service.rs` — `SummaryService`, orquestração assíncrona em background, cancelamento
  por `meeting_id` e cache do resumo-base em inglês (`ENGLISH_CACHE_FIELD`).
- `processor.rs` — `chunk_text` (chunking por tokens com overlap), `rough_token_count`,
  `clean_llm_markdown_output`, `extract_meeting_name_from_markdown`, `generate_meeting_summary`.
- `llm_client.rs` — `LLMProvider { OpenAI, Claude, Groq, Ollama, OpenRouter, BuiltInAI, CustomOpenAI }`
  e um `generate_summary` único que normaliza requisição/resposta por provedor.
  Timeout global de 300 s (`REQUEST_TIMEOUT_DURATION`).
- `templates/` — carrega os JSON de `frontend/src-tauri/templates/` (empacotados via
  `bundle.resources`) e permite override por template do usuário em
  `<app_data_dir>/templates/`. O arquivo define `sections[]` com `title`, `instruction`,
  `format` (`paragraph|list|string`) e `item_format` opcional.
- `language_detection.rs` — `whatlang` sobre os textos do transcript, com
  `MIN_MEANINGFUL_CHARS = 20` e `MIN_RELIABLE_CONFIDENCE = 0.25`; o resultado é gravado em
  `metadata.json` da pasta da reunião (`summary/metadata.rs`).

### Built-in AI (sidecar)

Quando o provedor é `builtin-ai`, `frontend/src-tauri/src/summary/summary_engine/client.rs`
fala com `SidecarManager` (`summary/summary_engine/sidecar.rs`) por stdin/stdout
usando um protocolo JSON tagueado
(`#[serde(tag = "type", rename_all = "snake_case")]`, requisição `generate`).
O manager mantém *keep-alive*, health flag e contagem de requisições em voo; o desligamento
é disparado por `force_shutdown_sidecar()` no `RunEvent::Exit` de `lib.rs` e por
`shutdown_sidecar_gracefully()` quando o usuário troca de modelo/provedor
(`api::api_save_model_config`). Modelos GGUF disponíveis: `qwen3.5:2b`, `qwen3.5:4b`,
`gemma3:4b`, `gemma3:1b` (`frontend/src-tauri/src/summary/summary_engine/models.rs`).

## Persistence Layer

`database/manager.rs` expõe `DatabaseManager` com um `SqlitePool` e roda
`sqlx::migrate!("./migrations")` na conexão. O arquivo é
`<app_data_dir>/meeting_minutes.sqlite`; se ele não existir e houver um
`meeting_minutes.db` legado (do backend Python arquivado), o conteúdo é copiado antes
da criação — é o caminho de migração histórica.

Detalhes arquiteturais relevantes:

- **Recuperação de WAL corrompido**: se a abertura falhar com `malformed`/`corrupt`,
  o manager remove `-wal`/`-shm` órfãos e tenta de novo.
- **Cleanup determinístico**: `cleanup()` faz `PRAGMA wal_checkpoint(TRUNCATE)` e fecha o
  pool; é chamado no `RunEvent::Exit`.
- **First launch**: `is_first_launch` decide se o app emite `first-launch-detected`
  (fluxo de importação de banco legado) ou registra `AppState` direto
  (`database/setup.rs`). Enquanto o primeiro launch não é resolvido, **`AppState` não existe**
  — por isso vários comandos usam `try_state` e falham com mensagem amigável.
- **Repositórios**: `repositories/{meeting,transcript,transcript_chunk,summary,setting}.rs`
  encapsulam SQL; `Setting` é uma linha única com `id = '1'`.
- **Schema à frente do código**: quatro construções criadas por migration não têm nenhum
  consumidor (`meeting_notes`, `licensing` + `grace_period`, `transcripts.speaker`,
  `settings.geminiApiKey`). As migrations rodam e as tabelas existem, mas nenhum repositório
  as lê ou escreve. Detalhamento em [`project-overview.md`](./project-overview.md).

## Tauri IPC: Commands And Events

**Comandos (Frontend → Rust)** — declarados com `#[tauri::command]`, agrupados em
módulos `*_commands.rs` e registrados numa única lista em
`frontend/src-tauri/src/lib.rs` (`.invoke_handler(tauri::generate_handler![...])`).

```rust
// frontend/src-tauri/src/lib.rs
#[tauri::command]
async fn start_recording<R: Runtime>(
    app: AppHandle<R>,
    mic_device_name: Option<String>,
    system_device_name: Option<String>,
    meeting_name: Option<String>,
) -> Result<(), String> { /* delega para audio::recording_commands */ }
```

```typescript
// frontend/src/services/recordingService.ts (padrão do repositório)
await invoke('start_recording', { mic_device_name, system_device_name, meeting_name });
```

**Eventos (Rust → Frontend)** — `app.emit("nome", payload)` no core, `listen<T>('nome', cb)`
na UI. O catálogo completo de eventos está em [`data-flow.md`](./data-flow.md).

O acoplamento é intencionalmente fino: a UI **não** contém regra de negócio de áudio,
transcrição ou sumarização; ela invoca comandos e reage a eventos.

## Concurrency And State

- `Arc<RwLock<T>>` (tokio) para estado compartilhado entre tasks async —
  ex.: `NotificationManagerState`, `RecordingState::audio_sender`.
- `Arc<AtomicBool>` / `AtomicU32` / `AtomicU64` para flags e contadores de hot path.
- `Mutex` da std para estado sincrônico raro (`MODELS_DIR`, `LANGUAGE_PREFERENCE`,
  `METADATA_WRITE_LOCK`).
- `mpsc::UnboundedSender/Receiver` para os canais de áudio (captura → pipeline → transcrição/gravação).
- `tokio_util::sync::CancellationToken` para cancelar geração de resumo e downloads.
- `ringbuf::HeapRb` (SPSC lock-free) no caminho Core Audio do macOS.
- Estado global do app: `state::AppState { db_manager }`, registrado via `app.manage(...)`.

## Performance-Aware Logging

`lib.rs` define `perf_debug!` e `perf_trace!`: expandem para `log::debug!`/`log::trace!`
sob `#[cfg(debug_assertions)]` e para **nada** em release. Use-os em qualquer caminho quente
(pipeline de áudio, loop de VAD, workers). O pipeline também usa `AudioMetricsBatcher`
(`audio/batch_processor.rs`) para agregar métricas em vez de logar por chunk, e
loga sumário a cada 200 chunks ou 60 s.

## Detected Layers And Patterns

A análise semântica do dotcontext sobre 189 arquivos (825 símbolos, 313 exportados)
identificou as camadas: `Components` (345 símbolos), `Models` (102), `Utils` (94),
`Services` (23), `Repositories` (17), `Config` (16), `Generators` (5).
O padrão dominante é **Service Layer** (confiança 0.85, 6 ocorrências) — visível em
`summary/service.rs`, `database/repositories/`, e nos serviços TypeScript
`frontend/src/services/*.ts`, que são wrappers 1-para-1 sobre `invoke`/`listen`.

Arquivo com mais importadores: `frontend/src/components/ui/button.tsx` (7), seguido de
`frontend/src/components/onboarding/OnboardingContainer.tsx` (4),
`frontend/src/components/ui/input.tsx` (3), `frontend/src/components/ui/switch.tsx` (3)
e `frontend/src/components/Sidebar/SidebarProvider.tsx` (3).

## Design Decisions And Trade-offs

| Decisão | Motivo | Custo aceito |
| --- | --- | --- |
| Sem tier HTTP entre UI e core | privacidade, latência, menos superfície de ataque | toda troca passa por serialização Tauri |
| Mixar antes de bifurcar | transcrição e gravação ouvem exatamente o mesmo sinal | não dá para transcrever mic e sistema separadamente (o campo `speaker` da migration `20251110000001` ainda não é preenchido por esse caminho) |
| VAD antes do Whisper | corta silêncio, reduz drasticamente a carga de inferência | risco de cortar início/fim de fala se os thresholds forem apertados demais |
| 1 worker de transcrição | ordem cronológica garantida dos segmentos | não aproveita paralelismo (existe `parallel_processor.rs` para lotes offline) |
| LLM local como sidecar, não in-process | isola crashes/OOM do `llama.cpp`, permite trocar modelo sem reiniciar o app | protocolo stdio próprio, gerência de ciclo de vida manual |
| Next.js `output: 'export'` | UI serializada em arquivos estáticos dentro do bundle | nenhum recurso de servidor Next (SSR, route handlers) disponível |
| API keys em colunas TEXT do SQLite | simplicidade e portabilidade entre plataformas | sem keychain/criptografia — ver [`security.md`](./security.md) |

## Legacy And Dead Code

Convive no repositório mas **não faz parte da arquitetura ativa**:
`frontend/src-tauri/src/lib_old_complex.rs`, `frontend/src-tauri/src/audio_v2/`
(sem `pub mod` correspondente em `lib.rs`), `audio/core-old.rs`,
`audio/recording_saver_old.rs`, `audio/recording_commands.rs.backup`,
e o diretório `backend/` (FastAPI/Docker arquivado). Ao mexer em áudio, confirme sempre
que está no arquivo referenciado por `audio/mod.rs` — não nos `*_old`.
