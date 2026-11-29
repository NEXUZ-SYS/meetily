---
type: doc
name: data-flow
description: How data moves through the system and external integrations
category: data-flow
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---

# Data Flow

## End-To-End Path

```
dispositivos de áudio
   ├─ microfone (cpal)                       audio/stream.rs  (AudioStream)
   └─ áudio do sistema (CoreAudio | CPAL)    audio/capture/{core_audio,system}.rs
                    │  AudioChunk (f32, 48 kHz, device_type)
                    ▼
        mpsc::UnboundedSender → AudioPipeline          audio/pipeline.rs
                    │
        AudioMixerRingBuffer (VecDeque mic + VecDeque sys)
                    │  extract_window() → janelas alinhadas
        ProfessionalAudioMixer::mix_window()
                    │  sinal mixado único
        ┌───────────┴───────────┐
        ▼                       ▼
  ContinuousVadProcessor   recording_sender_for_mixed
  (Silero → 16 kHz)        (48 kHz)
        │                       │
        ▼                       ▼
 transcription_sender   RecordingSaver + IncrementalAudioSaver
        │                       │  checkpoints a cada 30 s
        ▼                       ▼
 worker de transcrição    WAV final + metadata.json + transcripts.json
 (Whisper | Parakeet)          na pasta da reunião
        │
        │  emit("transcript-update")
        ▼
   TranscriptContext (React)  ──► IndexedDB (buffer de recuperação)
        │
        │  invoke("api_save_transcript")
        ▼
   SQLite  meetings / transcripts / transcript_chunks
        │
        │  invoke("api_process_transcript")
        ▼
   SummaryService → chunking → LLM (sidecar ou provedor) → summary_processes
        │
        │  invoke("api_get_summary")
        ▼
   AISummary / BlockNoteEditor na UI
```

## 1. Capture

Cada stream produz `AudioChunk { data: Vec<f32>, sample_rate, timestamp, chunk_id, device_type }`
(`audio/recording_state.rs`). `device_type` só tem dois valores:
`DeviceType::Microphone` e `DeviceType::System` — a convenção "microphone"/"system"
(nunca "input"/"output") vale em todo o repositório.

- **Microfone**: CPAL, aberto por `AudioStream::create` e gerenciado por
  `AudioStreamManager::start_streams` (`audio/stream.rs`). O áudio já sai da captura
  normalizado por EBU R128 (alvo −23 LUFS), com filtro passa-alta e supressão de ruído
  RNNoise disponíveis (`audio/audio_processing.rs`).
  **Não procure em `audio/capture/microphone.rs`** — é um stub com um `TODO`.
- **Áudio do sistema**: no macOS o default é *Core Audio aggregate device + tap*
  (`audio/capture/core_audio.rs`, crate `cidre`), alimentando um `ringbuf::HeapRb`
  lock-free com waker próprio; nas demais plataformas o caminho é CPAL loopback,
  rotulado `screencapturekit` em `audio/capture/backend_config.rs`.
- Taxas diferentes das do pipeline são reamostradas com `rubato` no momento da captura.

## 2. Mixing And Fork

`AudioPipeline::run` (`audio/pipeline.rs`) é um loop com timeout de 50 ms sobre o receiver:

1. `ring_buffer.add_samples(device_type, data)` — acumula por stream, com aviso de overflow
   (`warn!` para mic, `error!` para sistema, porque overflow de sistema causa distorção audível).
2. `extract_window()` — drena uma janela; se um dos lados não tem amostras suficientes,
   completa com **zero-padding** (silêncio) em vez de repetir a última amostra.
3. `mixer.mix_window()` — soma mic + sistema com *soft scaling* proporcional
   (`sum / sum.abs()` quando `|sum| > 1.0`) para prevenir clipping.
4. O mesmo buffer mixado alimenta os dois consumidores (VAD e gravação).

Chunks com `chunk_id >= u64::MAX - 10` são **sinais de flush** e não contêm áudio válido:
disparam `flush_remaining_audio()` no VAD.

## 3. Transcription

`ContinuousVadProcessor` devolve `SpeechSegment { samples, start_timestamp_ms, end_timestamp_ms, confidence }`.
Segmentos com menos de 800 amostras (50 ms @ 16 kHz) são descartados. Os aceitos viram
`AudioChunk` com `sample_rate: 16000` e seguem para `transcription_sender`.

`audio/transcription/worker.rs` consome a fila com **um worker** (`NUM_WORKERS = 1`,
para preservar a ordem cronológica) e chama o `TranscriptionEngine` ativo:

- `TranscriptionEngine::Whisper` / `Provider` → limiar de confiança **0.3**
- `TranscriptionEngine::Parakeet` → limiar **0.0** (Parakeet não retorna confiança)

Resultado aprovado vira `TranscriptUpdate { text, timestamp, source, sequence_id,
chunk_start_time, is_partial, confidence, audio_start_time, audio_end_time, duration }`
e é emitido como `transcript-update`. Na primeira fala da sessão o worker também emite
`speech-detected` uma única vez.

## 4. Recording To Disk

`RecordingSaver` (`audio/recording_saver.rs`) cria a pasta da reunião via
`create_meeting_folder` (`audio/audio_processing.rs`), no formato
`<nome_sanitizado>_<YYYY-MM-DD_HH-MM>` dentro da pasta base de gravações:

| Plataforma | Pasta base |
| --- | --- |
| macOS | `~/Movies/meetily-recordings` |
| Windows | `%USERPROFILE%\Music\meetily-recordings` |
| Linux/outros | `~/Documents/meetily-recordings` |

Dentro da pasta da reunião:

- `metadata.json` — nome, dispositivos, idioma de resumo detectado/fixado
  (`summary/metadata.rs` grava com lock e arquivo temporário `.metadata.json.tmp`).
- `transcripts.json` — segmentos acumulados, reescritos incrementalmente.
- `.checkpoints/` — só existe quando `auto_save` está ligado; `IncrementalAudioSaver`
  grava um checkpoint de áudio a cada 30 s (1.440.000 amostras @ 48 kHz) para permitir
  recuperação após crash.
- WAV final, escrito no `stop_and_save`.

## 5. Persistence

O frontend é quem decide persistir: `TranscriptContext` chama
`invoke('api_save_transcript', { meeting_title, transcripts, folder_path })`.
`api::api_save_transcript` (`frontend/src-tauri/src/api/api.rs`) desserializa em
`TranscriptSegment`, chama `TranscriptsRepository::save_transcript` e devolve o `meeting_id`
criado. A partir daí a reunião existe em SQLite.

Esquema (arquivo `<app_data_dir>/meeting_minutes.sqlite`):

| Tabela | Papel | Migration de origem | Em uso? |
| --- | --- | --- | --- |
| `meetings` | id, title, timestamps, `folder_path` | initial + `20251006000000_add_audio_sync_fields` | sim |
| `transcripts` | texto por segmento, `audio_start_time`/`audio_end_time`/`duration` | initial + `20251006000000` | sim |
| `transcripts.speaker` | qual fonte gerou o segmento (`mic`/`system`) | `20251110000001_add_speaker_field` | **não** — nunca lida nem escrita |
| `transcript_chunks` | texto agregado por reunião + modelo usado | initial | sim |
| `summary_processes` | status/resultado da sumarização, `result_backup` | initial + `20251101000000_add_summary_backup` | sim |
| `settings` | linha única `id='1'` com provedor, modelo e chaves de API | initial + migrations de chave | sim (exceto `geminiApiKey`) |
| `transcript_settings` | provedor/modelo de transcrição e chaves associadas | initial | sim |
| `meeting_notes` | notas do usuário em markdown + JSON BlockNote | `20251223000000_add_meeting_notes` | **não** — zero consumidores |
| `licensing` | licença PRO (RSA), expiração e `grace_period` | `20251105120000`, `20251110000000` | **não** — zero código Rust |

As quatro construções marcadas como não usadas existem no banco (as migrations rodam), mas
nenhum repositório ou comando as toca. Não desenhe fluxo de dado sobre elas.

`api_get_meetings`, `api_get_meeting_transcripts`, `api_search_transcripts`,
`api_delete_meeting` e `api_save_meeting_title` completam o CRUD exposto ao frontend.

## 6. Summarization

1. UI chama `api_process_transcript` (`summary/commands.rs`).
2. `SummaryService::process_transcript_background` roda em task própria, registrando o
   processo em `summary_processes` e aceitando cancelamento por `meeting_id`
   (`SummaryService::cancel_summary`, exposto como `api_cancel_summary`).
3. `processor::chunk_text` divide o transcript por contagem aproximada de tokens
   (`rough_token_count`) com overlap.
4. `language_detection::detect_summary_language` (whatlang) escolhe o idioma; o serviço
   mantém um cache do resumo-base em inglês e reaproveita quando o usuário troca o idioma
   de saída. A preferência fixada vai para `metadata.json` da reunião.
5. `llm_client::generate_summary` despacha para o provedor configurado:
   - `BuiltInAI` → `summary_engine::client::generate_with_builtin` → `SidecarManager`
     (stdin/stdout JSON com o processo `llama-helper`).
   - `Ollama` → HTTP em `ollamaEndpoint` (default `http://localhost:11434`).
   - `OpenAI` / `Claude` / `Groq` / `OpenRouter` / `CustomOpenAI` → HTTPS com a chave
     lida de `settings`.
6. O markdown é limpo (`clean_llm_markdown_output`) e o resultado gravado em
   `summary_processes.result`, com backup do resultado anterior em `result_backup`.
7. A UI busca por `api_get_summary` e renderiza em `components/AISummary/` ou no
   editor BlockNote.

O molde do resumo vem dos templates JSON em `frontend/src-tauri/templates/`
(`standard_meeting`, `daily_standup`, `project_sync`, `retrospective`,
`sales_marketing_client_call`, `psychatric_session`), listáveis por `api_list_templates`.

## 7. UI State Synchronization

O `frontend/src/app/layout.tsx` empilha os providers na ordem em que o dado precisa fluir:

| Provider | Arquivo | O que sincroniza |
| --- | --- | --- |
| `SidebarProvider` | `components/Sidebar/SidebarProvider.tsx` | lista de reuniões, reunião atual, busca em transcripts, toggle de gravação |
| `RecordingStateProvider` | `contexts/RecordingStateContext.tsx` | máquina de estados `RecordingStatus` (`idle → starting → recording → stopping → processing → saving → completed \| error`), com sincronização periódica contra o backend para resolver dessincronia após refresh |
| `TranscriptProvider` | `contexts/TranscriptContext.tsx` | buffer de segmentos, espelho em IndexedDB, título da reunião, `markMeetingAsSaved` |
| `ConfigProvider` | `contexts/ConfigContext.tsx` | provedores LLM e modelos disponíveis |
| `OnboardingProvider` | `contexts/OnboardingContext.tsx` | passo atual e status de download dos modelos |
| `ImportDialogProvider`, `OllamaDownloadProvider`, `RecordingPostProcessingProvider`, `AnalyticsProvider`, `UpdateCheckProvider` | `contexts/`, `components/` | importação de áudio, downloads, pós-processamento, telemetria, atualização |

O ciclo padrão é: **comando Tauri muda o estado no Rust → Rust emite evento → listener React
atualiza o state → o contexto propaga para os componentes**. Serviços em
`frontend/src/services/` (`recordingService`, `transcriptService`, `storageService`,
`configService`, `updateService`, `indexedDBService`) são wrappers 1-para-1 sobre
`invoke`/`listen` — nenhum componente chama `invoke` "cru" no caminho de gravação.

## Tauri Event Catalog

Eventos emitidos pelo core Rust (`app.emit`):

| Evento | Origem | Payload/uso |
| --- | --- | --- |
| `recording-startup-progress` | `audio/recording_commands.rs` | progresso da inicialização dos streams |
| `recording-started` / `recording-stop-complete` / `recording-saved` | `audio/` | ciclo de vida da gravação |
| `recording-error` | `audio/` | falha na gravação |
| `first-audio-detected` | `audio/` | primeiro sinal com energia |
| `speech-detected` | `audio/transcription/worker.rs` | primeira fala da sessão (uma vez) |
| `transcript-update` | `audio/transcription/worker.rs` | `TranscriptUpdate` |
| `transcription-started` / `transcription-complete` / `transcription-queue-complete` | `audio/transcription/` | ciclo da fila |
| `transcription-progress` / `transcription-warning` / `transcription-error` / `transcript-error` | `audio/transcription/` | diagnóstico |
| `audio-levels` / `audio-status` | `audio/simple_level_monitor.rs` | medidores da UI |
| `chunk-drop-warning` | `audio/` | perda de chunk no pipeline |
| `microphone-recovered` | `audio/device_monitor.rs` | reconexão de dispositivo (AirPods/Bluetooth) |
| `system-audio-started` / `system-audio-stopped` | `audio/system_audio_commands.rs` | estado da captura de sistema |
| `model-download-progress` / `model-download-complete` / `model-download-error` | `whisper_engine/`, `parakeet_engine/` | download de modelos |
| `first-launch-detected` | `database/setup.rs` | dispara o fluxo de importação de banco |
| `database-initialized` | `database/commands.rs` | banco pronto |

Eventos escutados na UI incluem ainda `recording-paused`, `recording-resumed`,
`recording-stopped`, `parakeet-model-download-complete`, `builtin-ai-download-progress`,
`model-config-updated`, `request-recording-toggle` e os `tauri://*` do plugin de updater.

## Recovery Flows

Dois mecanismos independentes cobrem crash/fechamento inesperado:

- **Áudio**: `IncrementalAudioSaver` grava checkpoints em `.checkpoints/`.
  Os comandos `audio::incremental_saver::{has_audio_checkpoints, recover_audio_from_checkpoints,
  cleanup_checkpoints}` reconstroem o WAV a partir deles.
- **Transcript**: `frontend/src/services/indexedDBService.ts` mantém, no IndexedDB do
  webview, `MeetingMetadata { meetingId, title, startTime, lastUpdated, transcriptCount,
  savedToSQLite, folderPath }` e `StoredTranscript` por segmento. O hook
  `hooks/useTranscriptRecovery.ts` detecta reuniões com `savedToSQLite: false`, mostra
  preview em `components/TranscriptRecovery/TranscriptRecovery.tsx` e reexecuta o salvamento.

## Import And Retranscription

- **Importar áudio existente**: `audio/import.rs` expõe `select_and_validate_audio_command`,
  `validate_audio_file_command`, `start_import_audio_command`, `cancel_import_command`.
  O arquivo é decodificado por `symphonia` (`audio/decoder.rs`) e entra no mesmo caminho
  VAD → transcrição. Formatos aceitos vêm de `audio/constants.rs` e
  `frontend/src/constants/audioFormats.ts`.
- **Retranscrever**: `audio/retranscription.rs` (`start_retranscription_command`,
  `cancel_retranscription_command`, `is_retranscription_in_progress_command`) reprocessa
  o WAV salvo com outro modelo/idioma, substituindo os transcripts da reunião.

## External Integrations

Tudo que sai da máquina é opt-in e sai **do processo Rust** (não do webview):

| Destino | Quando | Onde no código |
| --- | --- | --- |
| Hugging Face | download de modelos Whisper (`ggml-*.bin`), Parakeet (ONNX) e GGUF | `whisper_engine/whisper_engine.rs`, `parakeet_engine/`, `summary/summary_engine/models.rs` |
| `localhost:11434` | Ollama local | `ollama/ollama.rs` |
| APIs de LLM (OpenAI, Anthropic, Groq, OpenRouter, endpoint custom) | sumarização e listagem de modelos | `summary/llm_client.rs` e módulos por provedor |
| PostHog (`https://us.i.posthog.com`) | telemetria, **desabilitada por padrão** | `analytics/analytics.rs` |
| GitHub Releases | verificação de atualização | `plugins.updater` em `tauri.conf.json`, `services/updateService.ts` |
