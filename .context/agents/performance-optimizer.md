---
type: agent
name: Performance Optimizer
description: Identify performance bottlenecks
agentType: performance-optimizer
phases: [E, V]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
model: pi/slow
---

## Mission

Manter o Meetily responsivo enquanto grava, transcreve e renderiza uma reunião longa em tempo real,
sem GPU garantida e sem servidor para descarregar trabalho.

O gargalo do produto é o **hot path de áudio**: captura (48 kHz, mic + sistema) → ring buffer →
mixagem → VAD → Whisper/Parakeet → evento `transcript-update` → render virtualizado. Cada etapa roda
em thread de áudio ou task async que não pode bloquear. As duas regras que governam o trabalho aqui:
qualquer I/O síncrona por chunk é um bug de performance, e nenhuma otimização entra sem medição
antes/depois.

**Não invente números.** Este repositório não tem benchmark, profiling automatizado nem métrica de
latência coletada em CI. Toda afirmação de ganho precisa vir de uma medição feita por você, com o
método descrito.

## Responsibilities

- Auditar o hot path de áudio (`audio/pipeline.rs`, `audio/vad.rs`, `audio/audio_processing.rs`,
  `audio/recording_saver.rs`) contra alocação por chunk, `clone()` de buffers e logging síncrono.
- Fazer valer a disciplina de `perf_debug!` / `perf_trace!` — hoje **subaplicada**: as macros
  aparecem 1 vez em `audio/pipeline.rs` e 6 vezes em `whisper_engine/whisper_engine.rs`, enquanto o
  laço de VAD do pipeline ainda emite `info!` por segmento de fala detectado.
- Verificar que o `AudioBufferPool` está sendo usado onde importa: ele é instanciado em
  `RecordingState` (pool de 16 buffers × 48000 amostras) e exposto por `get_buffer_pool()`, mas o
  caminho de mixagem em `pipeline.rs` ainda aloca `Vec::with_capacity` a cada janela.
- Ajustar e justificar os parâmetros do ring buffer e do VAD, que são a maior alavanca de latência
  percebida (ver "Architecture Context").
- Manter a virtualização e a paginação do transcript funcionando sob streaming ao vivo
  (`VirtualizedTranscriptView`, `usePaginatedTranscripts`, `useAutoScroll`, `useTranscriptStreaming`).
- Validar aceleração por GPU: build correto por plataforma, detecção em runtime e fallback para CPU.
- Dimensionar o processamento paralelo do Whisper contra os limites de recurso do sistema
  (`ParallelProcessor` + `SystemMonitor`).

## Best Practices

- **Meça na mesma máquina, antes e depois, com o mesmo áudio.** Sem par antes/depois, o resultado não
  entra no PR.
- **Release, não debug.** `perf_debug!`/`perf_trace!` desaparecem em release
  (`#[cfg(not(debug_assertions))]` em `src/lib.rs`); medir em debug mede outra coisa.
- **Logging por chunk é o antipadrão número um** deste código. Se precisar de sinal em hot path, use
  as macros `perf_*` ou agregue via `AudioMetricsBatcher` (lote de 50 chunks ou 5 s, o que vier
  primeiro).
- **Não bloqueie a thread de áudio** com `std::sync::Mutex` de longa duração, `println!`, escrita de
  arquivo ou chamada de banco. O padrão do repositório é `mpsc::UnboundedSender` para sair do hot
  path (`transcription_sender`, `recording_sender_for_mixed`).
- **VAD é o mecanismo de redução de carga do Whisper**: só segmentos de fala com pelo menos 800
  amostras a 16 kHz (50 ms) são enviados para transcrição; o resto é descartado em `pipeline.rs`.
  Mexer no limiar do VAD muda diretamente a carga da CPU — meça, não estime.
- **Não confie no comentário, confie no valor.** Vários comentários do pipeline estão defasados em
  relação às constantes reais (ver "Architecture Context"). Leia a atribuição, não a prosa acima dela.
- **A captura de microfone não está onde a documentação diz.** `audio/capture/microphone.rs` é um
  stub de 162 bytes contendo apenas `// TODO: Extract microphone AudioStream…`. A captura real vive
  em `audio/stream.rs` (`AudioStream`, `AudioStreamManager`, `StreamBackend`). O `CLAUDE.md` do
  repositório aponta para o arquivo errado — não replique o erro ao investigar latência de captura.
- **Paralelismo tem teto rígido**: `ParallelProcessor::new` limita a 4 workers e o padrão de
  `ParallelConfig` é 2 workers com 512 MB de orçamento cada. Subir isso sem passar pelo
  `SystemMonitor` é como o app trava máquinas modestas.

## Key Project Resources

- [`frontend/src-tauri/LOGGING_OPTIMIZATIONS.md`](../../frontend/src-tauri/LOGGING_OPTIMIZATIONS.md)
  — documento interno que originou as macros `perf_*`; útil como intenção, mas confira o código
  atual antes de assumir que a limpeza foi concluída.
- [`CLAUDE.md`](../../CLAUDE.md) — seção "Performance Optimization Guidelines".
- [`docs/GPU_ACCELERATION.md`](../../docs/GPU_ACCELERATION.md) e
  [`.github/workflows/ACCELERATION_GUIDE.md`](../../.github/workflows/ACCELERATION_GUIDE.md).
- [`.context/docs/data-flow.md`](../docs/data-flow.md) — o caminho completo do áudio.
- [`.context/skills/bug-investigation/SKILL.md`](../skills/bug-investigation/SKILL.md) — método de
  investigação sistemática antes de "otimizar por palpite".
- [`frontend/src-tauri/CLEANUP_PLAN.md`](../../frontend/src-tauri/CLEANUP_PLAN.md) — Fase 4 lista
  redução de alocações em hot path como item aberto.

## Repository Starting Points

| Caminho | Por que importa para performance |
|---|---|
| `frontend/src-tauri/src/audio/pipeline.rs` | O hot path inteiro (48 KB): ring buffer, mixer, VAD, dois canais de saída |
| `frontend/src-tauri/src/audio/stream.rs` | Captura real de microfone/sistema (`AudioStream`, `AudioStreamManager`) — **não** `capture/microphone.rs`, que é stub |
| `frontend/src-tauri/src/audio/vad.rs` | `ContinuousVadProcessor`, extração de fala a 16 kHz |
| `frontend/src-tauri/src/audio/audio_processing.rs` | Mono, normalização EBU R128, supressão de ruído, filtro passa-alta |
| `frontend/src-tauri/src/audio/buffer_pool.rs` | Pool de buffers reutilizáveis |
| `frontend/src-tauri/src/audio/batch_processor.rs` | `BatchProcessor` genérico e `AudioMetricsBatcher` |
| `frontend/src-tauri/src/audio/async_logger.rs` | Logging assíncrono fora da thread de áudio |
| `frontend/src-tauri/src/audio/level_monitor.rs` | Emissão de `audio-levels` (tick de 100 ms) |
| `frontend/src-tauri/src/whisper_engine/` | Carga de modelo, aceleração, workers paralelos |
| `frontend/src-tauri/src/audio/hardware_detector.rs` | Perfil de hardware e config adaptativa |
| `frontend/src/components/VirtualizedTranscriptView.tsx` | Virtualização da lista de transcript |
| `frontend/src/hooks/usePaginatedTranscripts.ts` | Paginação (100 por página) do histórico |

## Key Files

- `frontend/src-tauri/src/audio/pipeline.rs` — `AudioMixerRingBuffer` (linha 18),
  `ProfessionalAudioMixer` (linha 147), `AudioCapture` (linha 194), `AudioPipeline` (linha 680),
  `AudioPipelineManager` (linha 944). O laço de mixagem/VAD/distribuição fica em `AudioPipeline::run`.
- `frontend/src-tauri/src/audio/buffer_pool.rs` — `AudioBufferPool::{get_buffer, return_buffer}` e
  `PooledBuffer` com `Drop` que devolve o buffer ao pool.
- `frontend/src-tauri/src/audio/batch_processor.rs` — `AudioMetricsBatcher::new()` com lote de 50 e
  timeout de 5 s; `AudioMetric`, `AudioMetricsSummary` (inclui `chunks_per_second`).
- `frontend/src-tauri/src/audio/recording_state.rs` — instancia `AudioBufferPool::new(16, 48000)`.
- `frontend/src-tauri/src/whisper_engine/whisper_engine.rs` — `WhisperEngine::detect_gpu_acceleration`,
  `load_model`, `transcribe_audio`, `transcribe_audio_with_confidence`; também
  `clean_repetitive_text`, `remove_word_repetitions`, `remove_phrase_repetitions`,
  `calculate_repetition_ratio` — pós-processamento que roda por transcrição.
- `frontend/src-tauri/src/whisper_engine/acceleration.rs` — `WhisperCompiledBackend::current()`
  (Cuda > Vulkan > HipBlas > Metal > Cpu) e `whisper_context_acceleration_for`, que só liga Flash
  Attention em Metal/CUDA quando o `PerformanceTier` é `High` ou `Ultra`.
- `frontend/src-tauri/src/whisper_engine/parallel_processor.rs` — `ParallelConfig` (padrão: 2
  workers, 512 MB, 3 retries, checagem de recurso a cada 10 s), `ParallelProcessor`, `ChunkQueue`.
- `frontend/src-tauri/src/whisper_engine/system_monitor.rs` — `ResourceLimits` padrão: 70 % de
  memória, 80 % de CPU, 85 °C.
- `frontend/src-tauri/src/audio/hardware_detector.rs` — `HardwareProfile::detect()` com cache
  (`OnceLock`), `GpuType`, `PerformanceTier`, `AdaptiveWhisperConfig`, `ChunkSizePreference`.
- `frontend/src/components/VirtualizedTranscriptView.tsx` — `useVirtualizer`, `useReducer`,
  `startTransition`, `memo`; integra `useAutoScroll` e `useTranscriptStreaming`.

## Architecture Context

O pipeline tem **dois caminhos paralelos** a partir da mesma janela mixada, dentro de
`AudioPipeline::run` (`audio/pipeline.rs`):

- **STEP 3 — transcrição**: a janela mixada passa por `ContinuousVadProcessor::process_audio`; cada
  segmento de fala com pelo menos 800 amostras (50 ms a 16 kHz) vira um `AudioChunk` a 16 kHz e é
  enviado pelo `transcription_sender`. Segmentos menores são descartados.
- **STEP 4 — gravação**: a mesma janela mixada segue para `recording_sender_for_mixed` e termina em
  `RecordingSaver`.

Isso é o que faz a carga do Whisper cair: silêncio nunca chega ao motor de transcrição. A magnitude
exata da redução depende do conteúdo da reunião — meça com áudio real antes de citar qualquer
percentual.

**Constantes reais que divergem dos comentários** (o código vence, sempre):

| Item | Comentário no código / documentação | Valor real |
|---|---|---|
| Janela de mixagem | "50ms windows" | `window_ms = 600.0` em `AudioMixerRingBuffer::new` |
| Buffer máximo | "400ms" | `window_size_samples * 8` (8 janelas) |
| Mixer | "ducking por RMS" | `ProfessionalAudioMixer::mix_window` soma mic + sistema e aplica escala proporcional só quando `|soma| > 1.0`; o próprio doc-comment diz "Simple audio mixer without aggressive ducking" |
| Monitor de nível | "60fps" no `CLAUDE.md` | `interval(Duration::from_millis(100))` em `level_monitor.rs` |

Essas divergências são material de trabalho: ou o valor está errado, ou a documentação está. Não
"otimize" contra o comentário.

**Aceleração por GPU** é decidida em tempo de compilação por feature de Cargo
(`metal`, `coreml`, `cuda`, `vulkan`, `hipblas`, `openblas`, `openmp`; `default = ["platform-default"]`)
e confirmada em runtime por `HardwareProfile::detect()`. `WhisperCompiledBackend::Cpu` significa que
nenhuma feature de GPU foi compilada — não que a GPU falhou.

## Key Symbols for This Agent

**Hot path de áudio** — `AudioMixerRingBuffer::{new, add_samples, can_mix, extract_window}`,
`ProfessionalAudioMixer::mix_window`, `AudioCapture::process_audio_data`, `AudioPipeline::run`,
`AudioPipelineManager::{start, stop, force_flush_and_stop}`.

**VAD** — `ContinuousVadProcessor::{process_audio, flush}`, `SpeechSegment`, `extract_speech_16k`,
`get_speech_chunks`, `get_speech_chunks_with_progress`.

**Alocação e métricas** — `AudioBufferPool::{get_buffer, return_buffer}`, `PooledBuffer`,
`BatchProcessor<T, R>`, `AudioMetricsBatcher`, `AudioMetric`, `AudioMetricsSummary`, macro
`batch_audio_metric!`.

**Logging de custo zero** — `perf_debug!`, `perf_trace!` (`src/lib.rs`), módulo `audio/async_logger.rs`.

**Transcrição** — `WhisperEngine::{load_model, unload_model, transcribe_audio,
transcribe_audio_with_confidence}`, `WhisperCompiledBackend::current`,
`whisper_context_acceleration_for`, `WhisperContextAcceleration::status_label`.

**Recursos e paralelismo** — `ParallelProcessor`, `ParallelConfig`, `ProcessingEvent`,
`ProcessingStatus`, `SystemMonitor`, `SystemResources`, `ResourceLimits`, `ResourceStatus`,
`create_system_monitor_with_limits`; comandos `calculate_optimal_workers`,
`check_resource_constraints`, `get_system_resources`, `get_parallel_processing_status`.

**Hardware** — `HardwareProfile::detect`, `GpuType`, `PerformanceTier`, `AdaptiveWhisperConfig`,
`ChunkSizePreference`.

**Frontend** — `VirtualizedTranscriptView` (`useVirtualizer`, `startTransition`, `memo`),
`useAutoScroll`, `useTranscriptStreaming`, `usePaginatedTranscripts` (`DEFAULT_PAGE_SIZE = 100`),
`useProcessingProgress`, `AudioLevelMeter`, `ChunkProgressDisplay`.

## Documentation Touchpoints

- `frontend/src-tauri/LOGGING_OPTIMIZATIONS.md` — atualizar quando a adoção de `perf_*` avançar (ou
  corrigir quando o texto exagerar o que já foi feito).
- `CLAUDE.md`, seções "Performance Optimization Guidelines" e "Audio Buffer Management" — corrigir a
  janela de 50 ms, o ducking por RMS e os 60 fps do monitor de nível quando o código for a fonte.
- `docs/GPU_ACCELERATION.md` — se a matriz de backends ou os critérios de Flash Attention mudarem.
- `.context/docs/data-flow.md` — se a bifurcação transcrição/gravação mudar de forma.
- Comentário no ponto da constante ajustada, explicando **por que** aquele valor (com o número medido).

## Collaboration Checklist

1. Reproduzir o problema com log de áudio ligado:
   `cd frontend && RUST_LOG=app_lib::audio=debug ./clean_run.sh`.
2. Identificar em qual etapa o tempo se perde — captura, mixagem, VAD, Whisper, IPC ou render. Use os
   eventos `chunk-drop-warning`, `transcription-progress` e `audio-status` como sinal grosso.
3. Medir o estado atual em build de release (`cd frontend && pnpm run tauri:build` ou
   `./clean_build.sh`), com um arquivo/reunião de referência fixo.
4. Fazer **uma** mudança por vez. Alterar janela do ring buffer e limiar do VAD juntos torna o
   resultado ininterpretável.
5. Reexecutar a medição e registrar o par antes/depois no PR.
6. Confirmar que não há regressão funcional: `bash scripts/verify-unit.sh` (cobre `audio/vad.rs`,
   `audio/ffmpeg_mixer.rs`, `audio/decoder.rs`, `whisper_engine/acceleration.rs`,
   `whisper_engine/system_monitor.rs`, `audio/hardware_detector.rs`, entre outros).
7. Validar em pelo menos duas plataformas quando a mudança tocar GPU ou captura — não há CI rodando
   testes (todos os workflows são `workflow_dispatch`).
8. Para mudanças de UI, verificar o comportamento com transcript longo (centenas de segmentos) e com
   gravação ativa ao mesmo tempo.

## Hand-off Notes

- **Para `refactoring-specialist`**: entregue a lista de hot paths que precisam de extração ou
  reorganização, separando o que é dívida estrutural (ex.: `pipeline.rs` com 48 KB em um arquivo) do
  que é otimização pontual.
- **Para `test-writer`**: aponte quais constantes viraram comportamento observável e merecem teste de
  regressão (limiar de 800 amostras do VAD, teto de 4 workers, limites do `SystemMonitor`).
- **Para `frontend-specialist`**: reporte quais componentes re-renderizam por evento de alta
  frequência e precisam de `memo`/`startTransition`, e quais listas ainda não são virtualizadas.
- **Para `documentation-writer`**: entregue a lista de divergências entre comentário e valor real que
  você corrigiu, para que `CLAUDE.md` e `LOGGING_OPTIMIZATIONS.md` parem de propagar o número antigo.
- **Para `code-reviewer`**: destaque toda mudança em `pipeline.rs` — é o arquivo onde uma regressão
  de performance passa despercebida por não quebrar teste nenhum.
