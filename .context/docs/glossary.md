---
type: doc
name: glossary
description: Project terminology, type definitions, domain entities, and business rules
category: glossary
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---

# Glossary

Cada termo abaixo é definido **como é usado neste repositório**, com ponteiro para o arquivo
onde ele aparece. Quando o uso local difere do sentido genérico da indústria, isso está dito
explicitamente.

## Product And Domain

**Meetily** — nome do produto. O binário/bundle chama-se `meetily`
(`frontend/src-tauri/tauri.conf.json`), o pacote npm também (`frontend/package.json`),
o crate Rust é `meetily` com a lib nomeada `app_lib`. O repositório, por razões históricas,
chama-se `meeting-minutes`.

**Reunião (meeting)** — entidade central. Existe em três lugares simultaneamente:
linha na tabela `meetings` do SQLite, pasta no disco
(`<nome>_<YYYY-MM-DD_HH-MM>` em `meetily-recordings/`) e registro no IndexedDB do webview.
Ao deletar, os três precisam ser tratados.

**Transcript** — a coleção de segmentos de fala transcritos de uma reunião. No frontend é
`Transcript` / `TranscriptSegmentData` (`frontend/src/types/index.ts`); no Rust é
`TranscriptSegment` (`audio/recording_saver.rs`) e a tabela `transcripts`.

**Segmento** — uma unidade de transcript, delimitada pelo VAD (não por tempo fixo).
Carrega `audio_start_time`, `audio_end_time` e `duration` em segundos desde o início da
gravação, o que permite sincronizar o player com o texto
(migration `20251006000000_add_audio_sync_fields.sql`).

**Speaker** — coluna `speaker` em `transcripts`, prevista para guardar `'mic'` ou `'system'`
(migration `20251110000001_add_speaker_field.sql`). **Construção órfã**: a camada de banco
nunca lê nem escreve essa coluna. O pipeline mixa os dois canais antes de transcrever, então
a informação sequer existe no ponto em que o segmento é gravado. Diarização de falantes não
existe na edição community.

**Summary (resumo)** — saída do LLM sobre o transcript, guardada em
`summary_processes.result` como markdown. `result_backup` preserva a versão anterior quando
uma regeneração falha ou é cancelada.

**Template de resumo** — arquivo JSON que define as seções do resumo e a instrução dada ao
LLM para cada uma. Vivem em `frontend/src-tauri/templates/` (`standard_meeting.json`,
`daily_standup.json`, `project_sync.json`, `retrospective.json`,
`sales_marketing_client_call.json`, `psychatric_session.json`) e são carregados por
`summary/templates/loader.rs`. Cada seção tem `title`, `instruction`,
`format` (`paragraph|list|string`) e `item_format` opcional (ex.: uma tabela markdown de
action items). O usuário pode sobrescrever colocando um JSON de mesmo nome em
`<app_data_dir>/templates/`.

**Onboarding** — fluxo de primeira execução que baixa os modelos necessários.
Estado em `OnboardingStatus { version, completed, current_step, model_status, last_updated }`
(`frontend/src-tauri/src/onboarding.rs`), persistido na store
`onboarding-status.json`; UI em `frontend/src/components/onboarding/` e
`frontend/src/contexts/OnboardingContext.tsx`.

**Transcript recovery** — recuperação de uma reunião interrompida por crash ou fechamento
inesperado. Combina o espelho em IndexedDB (`frontend/src/services/indexedDBService.ts`,
flag `savedToSQLite`) com os checkpoints de áudio no disco. Orquestrado por
`frontend/src/hooks/useTranscriptRecovery.ts` e apresentado em
`frontend/src/components/TranscriptRecovery/TranscriptRecovery.tsx`.

**Retranscription** — reprocessar o WAV já salvo com outro modelo ou idioma, substituindo
os transcripts existentes (`frontend/src-tauri/src/audio/retranscription.rs`).
Diferente de **import**, que traz um arquivo de áudio externo para dentro do app
(`frontend/src-tauri/src/audio/import.rs`).

**PRO** — edição paga. A tabela `licensing` prevê guardar a licença (chave RSA cifrada, hash
de assinatura, expiração, `grace_period`), mas é **órfã**: não há nenhum código Rust que a
leia, escreva ou valide. Hoje é só schema.

**Construção órfã (schema)** — tabela ou coluna criada por migration sem nenhum consumidor
no código. Neste repositório são quatro: `meeting_notes`, `licensing` (+ `grace_period`),
`transcripts.speaker` e `settings.geminiApiKey`. Ver
[`project-overview.md`](./project-overview.md).

## Audio

**AudioChunk** — unidade que trafega entre captura, pipeline e consumidores:
`{ data: Vec<f32>, sample_rate: u32, timestamp: f64, chunk_id: u64, device_type: DeviceType }`
(`frontend/src-tauri/src/audio/recording_state.rs`).

**microphone / system** — os dois únicos tipos de fonte
(`DeviceType::Microphone`, `DeviceType::System`). **Nunca** use "input"/"output" para
se referir a eles; a convenção vale para variáveis, argumentos de comando Tauri e logs.

**Ring buffer** — aqui, `AudioMixerRingBuffer` (`audio/pipeline.rs`): dois `VecDeque<f32>`
(um por fonte) que acumulam amostras até haver uma janela alinhada para mixar.
Não confundir com o `ringbuf::HeapRb` SPSC lock-free usado no caminho Core Audio do macOS
(`audio/capture/core_audio.rs`), que é outra estrutura, com outro propósito.

**Janela de mixagem** — bloco de amostras extraído do ring buffer para mixar.
O código usa `window_ms = 600.0` (o comentário adjacente ainda diz "50ms" e está
desatualizado); `max_buffer_size` é 8 janelas. Quando um lado tem menos amostras que a
janela, o restante é preenchido com **zero-padding** (silêncio), nunca com repetição da
última amostra.

**Ducking por RMS** — técnica de abaixar automaticamente o áudio do sistema quando há fala
no microfone, medindo a energia RMS. **Está descrita na documentação histórica do projeto
mas não é o comportamento atual**: `ProfessionalAudioMixer` (`audio/pipeline.rs`) é
documentado no próprio arquivo como *"Simple audio mixer without aggressive ducking"* e hoje
soma os canais aplicando *soft scaling* proporcional. O nome da struct é herança.

**Soft scaling / prevenção de clipping** — quando a soma mic+sistema passa de ±1.0,
o mixer divide pela magnitude (`sum / sum.abs()`) em vez de cortar (`clamp`), evitando a
distorção de clipping duro.

**EBU R128 / LUFS** — padrão de loudness de broadcast. O microfone é normalizado para
**−23 LUFS** ainda na captura, via crate `ebur128` (`audio/audio_processing.rs`).
É por isso que o mixer não aplica pós-ganho.

**RNNoise** — supressão de ruído por rede neural, via crate `nnnoiseless`.
Usada em `audio/audio_processing.rs` (`NoiseSuppressionProcessor`) e no
`audio/ffmpeg_mixer.rs` (flag `RNNOISE_APPLY_ENABLED`).

**VAD (Voice Activity Detection)** — detecção de fala. Implementada com o modelo **Silero**
via crate `silero_rs`, encapsulada em `ContinuousVadProcessor` (`audio/vad.rs`).
O VAD roda obrigatoriamente a 16 kHz (faz o resample internamente) e devolve
`SpeechSegment { samples, start_timestamp_ms, end_timestamp_ms, confidence }`.
É o que define a fronteira dos segmentos — não há segmentação por tempo fixo.

**Redemption time** — janela de tolerância do VAD antes de declarar fim de fala, para não
picotar pausas naturais. Fixado em **400 ms** em todas as plataformas
(`AudioPipeline::new`, `audio/pipeline.rs`).

**Flush signal** — `AudioChunk` com `chunk_id >= u64::MAX - 10`. Não contém áudio: sinaliza
ao pipeline que drene o VAD. Usado no encerramento da gravação para não perder o último
trecho de fala.

**Checkpoint** — bloco de áudio gravado a cada 30 s (1.440.000 amostras @ 48 kHz) em
`<pasta da reunião>/.checkpoints/`, por `IncrementalAudioSaver`
(`audio/incremental_saver.rs`). Só existe quando `auto_save` está ligado. Base da
recuperação de áudio pós-crash.

**Core Audio tap** — mecanismo do macOS 14.4+ para capturar o áudio de saída do sistema
criando um *aggregate device* com um tap, acessado pelo crate `cidre`
(`audio/capture/core_audio.rs`). É o backend **default no macOS**. Requer a permissão
"Audio Capture" (`NSAudioCaptureUsageDescription`); se negada, o tap devolve **silêncio**,
não erro.

**ScreenCaptureKit** — o outro backend de áudio de sistema
(`AudioCaptureBackend::ScreenCaptureKit`, `audio/capture/backend_config.rs`).
No macOS é uma alternativa selecionável ao Core Audio tap; fora do macOS o rótulo
`screencapturekit` é o único disponível e corresponde ao caminho CPAL/loopback.

**WASAPI loopback** — API de áudio do Windows usada, através do CPAL, para capturar a saída
de som do sistema. O modo exclusivo do WASAPI pode conflitar com outros aplicativos de áudio.

**BlackHole** — driver de áudio virtual de terceiros para macOS. Aparece em
`audio/device_detection.rs`, `frontend/src/components/RecordingControls.tsx` e
`PermissionWarning.tsx` como caminho alternativo de captura de sistema, para usuários que
não podem usar o Core Audio tap.

**Playback monitor / aviso Bluetooth** — `audio/playback_monitor.rs` detecta quando a saída
ativa é um dispositivo Bluetooth, situação em que o perfil do fone degrada a qualidade do
microfone. A UI avisa via `frontend/src/components/BluetoothPlaybackWarning.tsx`;
o contexto completo está em `BLUETOOTH_PLAYBACK_NOTICE.md` na raiz.

**Device monitor** — `audio/device_monitor.rs`, responsável por detectar desconexão e
reconexão de dispositivos durante a gravação (o caso clássico é AirPods). Expõe
`poll_audio_device_events`, `get_reconnection_status` e `attempt_device_reconnect`.

## Transcription

**whisper-rs** — binding Rust para o `whisper.cpp`, usado com a feature `raw-api`.
Encapsulado em `WhisperEngine` (`whisper_engine/whisper_engine.rs`).

**Modelo ggml** — arquivo `ggml-<nome>.bin` do whisper.cpp, baixado de
`huggingface.co/ggerganov/whisper.cpp`. Variantes disponíveis no app: `tiny`, `base`,
`small`, `medium`, `large-v3`, `large-v3-turbo` e as quantizadas `*-q5_1`, `*-q5_0`.
Ficam em `<app_data_dir>/models/`.

**Parakeet** — modelo de ASR da NVIDIA NeMo, executado via ONNX Runtime (crate `ort`)
em `parakeet_engine/`. Usa dois grafos (`encoder-model` e `decoder_joint-model`), suporta
quantização int8 e **não retorna score de confiança** — por isso seu limiar no worker é 0.0,
enquanto o do Whisper é 0.3 (`audio/transcription/worker.rs`).

**TranscriptionProvider / TranscriptionEngine** — o trait e o enum que abstraem qual motor
transcreve (`audio/transcription/provider.rs`, `engine.rs`). É o ponto de extensão para
adicionar um novo motor.

**Confidence threshold** — limiar abaixo do qual o resultado é descartado sem emitir evento.
Depende do motor: `0.3` para Whisper/Provider, `0.0` para Parakeet.

**Aceleração** — features de GPU do Cargo: `metal`, `coreml` (macOS), `cuda`, `vulkan`,
`hipblas` (Windows/Linux) e otimizações de CPU `openblas`, `openmp`.
`whisper_engine/acceleration.rs` cuida da detecção em runtime; `frontend/scripts/auto-detect-gpu.js`
cuida da escolha em tempo de build.

## Summarization

**LLMProvider** — enum em `summary/llm_client.rs`:
`OpenAI`, `Claude`, `Groq`, `Ollama`, `OpenRouter`, `BuiltInAI`, `CustomOpenAI`.
Note que **Gemini não é um provedor** apesar da coluna `geminiApiKey` existir no banco.

**Built-in AI** — o LLM local embutido, identificado pelas strings `builtin-ai`,
`local-llama` ou `localllama`. Não usa chave de API. Modelos GGUF disponíveis:
`qwen3.5:2b`, `qwen3.5:4b`, `gemma3:4b`, `gemma3:1b`
(`summary/summary_engine/models.rs`).

**Sidecar** — o processo filho `llama-helper` (crate próprio em `llama-helper/`, baseado em
`llama-cpp-2`), declarado em `bundle.externalBin` do `tauri.conf.json` e gerenciado por
`SidecarManager` (`summary/summary_engine/sidecar.rs`). Comunicação por stdin/stdout com
mensagens JSON tagueadas; tem keep-alive, health flag e desligamento gracioso
(`shutdown_sidecar_gracefully`) ou forçado (`force_shutdown_sidecar`, chamado no
`RunEvent::Exit`).

**CustomOpenAI** — endpoint OpenAI-compatível fornecido pelo usuário. Configuração
`CustomOpenAIConfig { endpoint, apiKey, model, maxTokens, temperature, topP }`
(`summary/mod.rs`), guardada como JSON na coluna `customOpenAIConfig`.

**Chunking** — divisão do transcript em blocos antes de mandar ao LLM, por contagem
aproximada de tokens com sobreposição (`processor::chunk_text` e `rough_token_count`,
`summary/processor.rs`).

**English base summary** — estratégia do `SummaryService`: gerar primeiro um resumo-base em
inglês, cachear (`ENGLISH_CACHE_FIELD` em `summary/service.rs`) e traduzir/reescrever para
o idioma escolhido. Permite trocar o idioma de saída sem reprocessar o transcript inteiro.

**Detecção de idioma do resumo** — `summary/language_detection.rs` usa o crate `whatlang`
com `MIN_MEANINGFUL_CHARS = 20` e `MIN_RELIABLE_CONFIDENCE = 0.25`; devolve um
`SummaryLanguageDetectionReason` (`Detected`, `Tie`, `LowConfidence`, `Unsupported`, `Empty`)
e o resultado é gravado no `metadata.json` da pasta da reunião.

## Tauri And Platform

**Comando Tauri** — função Rust anotada com `#[tauri::command]` e registrada no
`invoke_handler!` de `frontend/src-tauri/src/lib.rs`. Chamada do frontend com
`invoke('nome', { args })`. É a fronteira de confiança do app: código privilegiado
acessível a qualquer script do webview. Comando não registrado no `invoke_handler!`
falha silenciosamente em runtime.

**Evento Tauri** — mensagem do Rust para o frontend, emitida com `app.emit("nome", payload)`
e consumida com `listen<T>('nome', cb)`. É o mecanismo de push (transcript ao vivo, níveis
de áudio, progresso de download). Catálogo completo em [`data-flow.md`](./data-flow.md).

**`app_lib`** — nome da biblioteca Rust do app (`[lib] name = "app_lib"` em
`frontend/src-tauri/Cargo.toml`). Aparece nos filtros de log:
`RUST_LOG=app_lib::audio=debug`.

**`app_data_dir`** — diretório de dados do app resolvido pelo Tauri
(`app.path().app_data_dir()`). Abriga `meeting_minutes.sqlite`, `models/`, `templates/`
customizados e as stores JSON. Nunca hardcode esse caminho.

**Store (plugin Tauri)** — arquivos JSON chave-valor persistidos pelo
`tauri-plugin-store`: `onboarding-status.json`, `recording_preferences.json`,
`analytics.json`.

**Capability** — bloco de permissões declarado em `app.security.capabilities` no
`tauri.conf.json`, associado a uma janela. Define o que os plugins podem fazer
(`fs:read-all`, `store:default`, `updater:default`, …).

**perf_debug! / perf_trace!** — macros definidas em `frontend/src-tauri/src/lib.rs` que
expandem para `log::debug!`/`log::trace!` em build de debug e para **nada** em release.
Uso obrigatório em caminhos quentes (pipeline de áudio, VAD, workers).

**Single instance** — plugin `tauri-plugin-single-instance` que impede uma segunda cópia do
app; a segunda invocação apenas foca a janela existente (`tray::focus_main_window`).

**Tray / hide-to-tray** — `frontend/src-tauri/src/tray.rs`. Fechar a janela principal
**não encerra o app**: o `on_window_event` chama `api.prevent_close()` e esconde a janela.
O encerramento real passa por `RunEvent::Exit`, onde o banco é limpo e o sidecar derrubado.

**FFmpeg sidecar** — binário do FFmpeg empacotado (`bundle.externalBin`), baixado em tempo
de build por `frontend/src-tauri/build.rs`. Usado para mixagem/encode em
`audio/ffmpeg.rs` e `audio/ffmpeg_mixer.rs`.

## Process And Repository

**Fork NEXUZ-SYS** — `origin` é `NEXUZ-SYS/meetily`; `upstream` é
`Zackriya-Solutions/meetily`. PRs internos vão para `origin/main`; contribuições ao projeto
original seguem a convenção do upstream (branch a partir de `devtest`).

**Backend legado** — o diretório `backend/` (Python/FastAPI + Docker + whisper-server).
**Arquivado e não suportado.** Não é dependência do app e seu CORS aberto é contexto
histórico, nunca uma API de produção.

**DevFlow / PREVC** — o fluxo de trabalho (Planning, Review, Execution, Validation,
Confirmation) configurado em `.context/.devflow.yaml`. Define a estratégia git
(`branch-flow`, `main` protegida, PR via `gh`, `versioning: none`) e o contrato de
verificação `verify.unit → scripts/verify-unit.sh`.

**dotcontext** — a ferramenta MCP que mantém `.context/` (docs, agents, skills, cache
semântico) sincronizado entre assistentes de IA.

**verify.unit** — o sinal de verificação do DevFlow neste projeto:
`bash scripts/verify-unit.sh`, que roda `cargo test` em `frontend/src-tauri`.
É executado automaticamente ao concluir uma task (`onTaskComplete: [unit]`).
