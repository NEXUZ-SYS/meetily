---
type: agent
name: Test Writer
description: Write comprehensive unit and integration tests
agentType: test-writer
phases: [E, V]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
model: default
output: validation-verdict
---

## Available Skills

The following skills provide detailed procedures for specific tasks. Activate them when needed:

| Skill | Description |
|-------|-------------|
| [test-generation](./../skills/test-generation/SKILL.md) | Generate comprehensive test cases for code. Use when Writing tests for new functionality, Adding tests for bug fixes (regression tests), or Improving test coverage for existing code |

## Mission

Escrever testes que de fato rodam neste repositório, e ser honesto sobre onde não é possível.

O estado real, verificado:

- **Rust é a única suíte com runner de verdade.** 37 módulos em `frontend/src-tauri/src/` têm bloco
  `#[cfg(test)]`, somando 192 funções anotadas com `#[test]` ou `#[tokio::test]`. Rodam com
  `cargo test`, encapsulado por `bash scripts/verify-unit.sh` — o único sinal de verificação
  declarado em `.context/.devflow.yaml` (`verify.unit`).
  *Esses dois números vêm de contagem estática do código-fonte, não de uma execução da suíte.*
  Confirme quantos testes de fato passam rodando `bash scripts/verify-unit.sh` antes de citar
  qualquer resultado — e note que a toolchain Rust (`cargo`/`rustc`/`rustup`) pode não estar
  instalada na máquina em que você está trabalhando.
- **JS/TS não tem runner configurado.** Existem 3 arquivos em `frontend/tests/lib/`, e nada mais:
  não há script `test` em `frontend/package.json`, não há Jest, Vitest ou Playwright nas
  dependências, e não há configuração de runner em lugar nenhum.
- **O CI não roda teste nenhum, e não há gate algum em PR.** Os 8 workflows em `.github/workflows/`
  são todos `workflow_dispatch` ou `workflow_call` — **nenhum** dispara em `pull_request` ou `push`.
  Nenhum executa `cargo test`, `cargo clippy`, `cargo fmt` ou `next lint`. Inclusive
  `pr-main-check.yml`, apesar do nome, só dispara manualmente e apenas valida o formato da versão em
  `tauri.conf.json`. Consequência prática: **nada impede um PR sem teste — ou com teste quebrado —
  de ser mergeado.** A suíte só roda se alguém a rodar localmente.
- **Cobertura de UI é praticamente inexistente.** Nenhum componente React tem teste.

Portanto: escreva teste Rust por padrão; para lógica de frontend, extraia primeiro para
`frontend/src/lib/` e trate a execução do teste JS como um problema em aberto, declarado como tal.
Nunca escreva `pnpm run test`, `npm run test` ou `jest` — nada disso existe aqui.

## Responsibilities

- Escrever testes inline `#[cfg(test)]` nos módulos Rust tocados por cada mudança, seguindo o padrão
  já estabelecido no repositório.
- Escrever teste de regressão para todo bug corrigido, ancorado no comportamento que quebrou.
- Escrever teste de caracterização antes de refatorações grandes, especialmente em módulos hoje sem
  cobertura (`audio/pipeline.rs`, `api/api.rs`, `audio/recording_manager.rs`,
  `whisper_engine/whisper_engine.rs`).
- Manter `bash scripts/verify-unit.sh` verde e rápido o suficiente para ser rodado a cada tarefa.
- Sinalizar explicitamente, em cada entrega, o que **não** foi coberto e por quê — a lacuna
  documentada vale mais que a falsa sensação de cobertura.
- Preferir extrair lógica pura de componentes React para `frontend/src/lib/`, que é o único formato
  de código de UI hoje testável no padrão dos 3 arquivos existentes.

## Best Practices

- **Teste no mesmo arquivo do código**, em `mod tests` com `#[cfg(test)]` — é o padrão unânime aqui;
  não existe diretório `tests/` de integração no crate.
- **Use `#[tokio::test]` para código async** (o crate já depende de `tokio` com features `full`).
- **Teste comportamento observável, não implementação.** Bons alvos concretos deste repositório:
  o limiar de 800 amostras do VAD antes de enviar segmento para transcrição, o teto de 4 workers em
  `ParallelProcessor::new`, os limites padrão de `ResourceLimits` (70 % memória / 80 % CPU / 85 °C),
  o `match` de provider → coluna em `SettingsRepository`, o parsing de `AudioCaptureBackend::from_string`.
- **Não escreva teste que depende de hardware** sem marcar isso. Testes em `audio/permissions.rs`,
  `audio/system_audio_stream.rs`, `audio/playback_monitor.rs` e `audio/devices/fallback.rs` só
  exercitam de verdade a plataforma do desenvolvedor.
- **Não escreva teste que exija modelo Whisper baixado ou chave de API.** Isole com dados sintéticos;
  `audio/decoder.rs` (16 testes) e `audio/import.rs` (15 testes) mostram como testar processamento de
  áudio sem depender de rede.
- **Não invente métricas de cobertura.** Não há `tarpaulin`, `llvm-cov` nem qualquer coleta
  configurada. Cite número de testes ou de módulos cobertos, nunca percentual.
- **Rode a suíte antes e depois** e compare a contagem: um teste que some silenciosamente é tão ruim
  quanto um teste que falha.

## Key Project Resources

- [`scripts/verify-unit.sh`](../../scripts/verify-unit.sh) — wrapper oficial:
  `cd frontend/src-tauri && exec cargo test "$@"`.
- [`.context/.devflow.yaml`](../.devflow.yaml) — `verify.unit: ["bash", "scripts/verify-unit.sh"]`,
  `verify.onTaskComplete: [unit]`.
- [`.context/docs/testing-strategy.md`](../docs/testing-strategy.md) — estratégia e lacunas.
- [`.context/skills/test-generation/SKILL.md`](../skills/test-generation/SKILL.md).
- [`.context/skills/bug-investigation/SKILL.md`](../skills/bug-investigation/SKILL.md) — reproduzir
  antes de testar.
- [`frontend/src-tauri/NOTIFICATION_TESTING.md`](../../frontend/src-tauri/NOTIFICATION_TESTING.md) —
  roteiro de teste manual do subsistema de notificações.
- ⚠️ [`AGENTS.md`](../../AGENTS.md) na raiz é um scaffold genérico **desatualizado**: manda rodar
  `npm run test` com Jest, o que não existe neste repositório. Não siga aquelas instruções.

## Repository Starting Points

| Caminho | Situação de teste |
|---|---|
| `frontend/src-tauri/src/audio/` | Melhor cobertura do repo: `decoder.rs` (16), `import.rs` (15), `retranscription.rs` (14), `device_detection.rs` (9), `vad.rs` (5), `hardware_detector.rs` (5), `capture/backend_config.rs` (5), `ffmpeg_mixer.rs` (4), `buffer_pool.rs` (3), `device_monitor.rs` (2), `incremental_saver.rs` (2), `system_audio_commands.rs` (2), e 1 cada em `common.rs`, `diagnostics.rs`, `permissions.rs`, `playback_monitor.rs`, `system_audio_stream.rs`, `system_detector.rs`, `capture/core_audio.rs`, `devices/fallback.rs` |
| `frontend/src-tauri/src/summary/` | `processor.rs` (21), `service.rs` (21), `metadata.rs` (8), `summary_engine/models.rs` (8), `language_detection.rs` (6), `templates/loader.rs` (4), `summary_engine/client.rs` (3), `summary_engine/commands.rs` (3), `template_commands.rs` (3), `templates/types.rs` (3), `templates/defaults.rs` (2), `templates/mod.rs` (2) |
| `frontend/src-tauri/src/whisper_engine/` | `acceleration.rs` (4), `system_monitor.rs` (3) |
| `frontend/src-tauri/src/ollama/metadata.rs` | 8 testes |
| `frontend/src-tauri/src/analytics/analytics.rs` | 2 testes |
| `frontend/src-tauri/src/onboarding.rs` | 1 teste |
| `frontend/tests/lib/` | 3 arquivos, sem runner declarado |
| **Sem cobertura alguma** | `audio/pipeline.rs`, `audio/recording_manager.rs`, `audio/recording_saver.rs`, `audio/recording_commands.rs`, `audio/stream.rs`, `api/api.rs`, `database/`, `whisper_engine/whisper_engine.rs`, `whisper_engine/parallel_processor.rs`, `parakeet_engine/`, todo `frontend/src/components/` |

## Key Files

- `scripts/verify-unit.sh` — ponto de entrada da verificação. O executor do DevFlow o roda a partir da
  raiz; o script faz o `cd` para `frontend/src-tauri`.
- `frontend/src-tauri/src/audio/vad.rs` — teste de referência para processamento de sinal com dados
  sintéticos; cobre `SpeechSegment` e `ContinuousVadProcessor`.
- `frontend/src-tauri/src/audio/decoder.rs` — a suíte mais densa do repositório (16 testes) para
  decodificação de áudio.
- `frontend/src-tauri/src/summary/processor.rs` e `summary/service.rs` — 21 testes cada; referência
  para testar orquestração assíncrona sem chamar provedor externo.
- `frontend/src-tauri/src/whisper_engine/acceleration.rs` — teste puro de matriz de decisão
  (`WhisperCompiledBackend::current`, `whisper_context_acceleration_for`); o formato ideal de teste
  determinístico neste código.
- `frontend/src-tauri/src/whisper_engine/system_monitor.rs` — teste de limites de recurso.
- `frontend/tests/lib/blocknote-markdown.test.ts` — usa `bun:test` (`describe`/`test`/`expect`/`mock`)
  para testar `blocksToMarkdownSafely`.
- `frontend/tests/lib/summary-language-preferences.test.js` — usa `bun:test` e faz
  `mock.module("@tauri-apps/api/core")` para stubar `invoke`, além de instalar um `localStorage` falso.
- `frontend/tests/lib/onboarding-summary-model.test.mjs` — não depende de runner: usa
  `node:assert/strict`, compila o `.ts` alvo com `typescript` (que **é** devDependency) e o executa em
  `node:vm`. É o único dos três que roda com `node <arquivo>` sem instalar nada além do `pnpm install`.

## Architecture Context

Três características da arquitetura determinam o que é testável e como:

1. **Comandos Tauri são funções `async` normais** com `#[tauri::command]`. Os que dependem apenas de
   argumentos e de estado próprio (`is_recording_paused`, `validate_audio_file_command`,
   `get_available_audio_backends`) são testáveis diretamente. Os que recebem `AppHandle<R>` ou
   `tauri::State<'_, AppState>` exigiriam um runtime Tauri de teste — por isso `api/api.rs` e
   `database/commands.rs` estão sem cobertura, e por isso a regra prática é **extrair a lógica para
   uma função pura e testar essa função**, deixando o comando como casca fina.
2. **O hot path de áudio é assíncrono e orientado a canal.** `AudioPipeline::run` consome
   `mpsc::UnboundedReceiver` e produz em dois `Sender`. Isso é testável com canais sintéticos, sem
   dispositivo de áudio — é o caminho para dar cobertura ao maior ponto cego do crate.
3. **A persistência é SQLite via `sqlx`,** com migrations aplicadas por `sqlx::migrate!("./migrations")`
   em `DatabaseManager::new`. Um teste de repositório pode usar base temporária e rodar as mesmas
   migrations, mas hoje nenhum teste faz isso — `database/` está inteiramente descoberto.

Do lado do frontend, o único formato hoje testado é **função pura em `frontend/src/lib/`**. Os 3
testes existentes cobrem exatamente isso: `blocknote-markdown.ts`, `summary-language-preferences.ts`
e `onboarding-summary-model.ts`. Componentes React, hooks e contextos não têm nenhuma infraestrutura
de teste — afirmar o contrário seria falso.

## Key Symbols for This Agent

**Alvos Rust com teste hoje** — `ContinuousVadProcessor`, `SpeechSegment`, `extract_speech_16k`,
`get_speech_chunks` (`audio/vad.rs`); `decode_audio_file`, `DecodedAudio` (`audio/decoder.rs`);
`validate_audio_file`, `AudioFileInfo` (`audio/import.rs`); `AudioCaptureBackend`, `BackendConfig`
(`audio/capture/backend_config.rs`); `HardwareProfile`, `GpuType`, `PerformanceTier`,
`AdaptiveWhisperConfig` (`audio/hardware_detector.rs`); `FFmpegAudioMixer`, `BufferStats`
(`audio/ffmpeg_mixer.rs`); `AudioBufferPool`, `PooledBuffer` (`audio/buffer_pool.rs`);
`WhisperCompiledBackend`, `WhisperContextAcceleration` (`whisper_engine/acceleration.rs`);
`SystemResources`, `ResourceLimits`, `ResourceStatus` (`whisper_engine/system_monitor.rs`);
`sanitize_analytics_properties` (`analytics/analytics.rs`).

**Alvos Rust prioritários sem teste** — `AudioMixerRingBuffer::{add_samples, can_mix, extract_window}`
e `ProfessionalAudioMixer::mix_window` (`audio/pipeline.rs`, ambos privados hoje — testáveis pelo
`mod tests` do próprio arquivo); `ParallelConfig` / `ParallelProcessor::new` (teto de 4 workers);
`SettingsRepository::{save_api_key, get_api_key}` (rejeição de provider desconhecido);
`RecordingManager::{pause_recording, resume_recording, get_recording_duration}`;
`WhisperEngine::{clean_repetitive_text, remove_word_repetitions, remove_phrase_repetitions,
calculate_repetition_ratio}` — funções puras de pós-processamento, alvo fácil e de alto valor.

**Alvos de frontend testáveis no formato atual** — `blocksToMarkdownSafely` (`lib/blocknote-markdown.ts`),
`isOllamaNotInstalledError` e `cn` (`lib/utils.ts`), `isAudioExtension` /
`getAudioFormatsDisplayList` (`constants/audioFormats.ts`), `loadBetaFeatures`
(`types/betaFeatures.ts`), utilitários de `lib/summary-languages.ts` e `lib/whisper.ts`.

## Documentation Touchpoints

- `.context/docs/testing-strategy.md` — documento canônico do estado e das lacunas; atualize a cada
  mudança material (novo módulo coberto, runner adotado, CI passando a rodar teste).
- `AGENTS.md` (raiz) — precisa ser corrigido: descreve `npm run test`/Jest, que não existem.
- `frontend/src-tauri/NOTIFICATION_TESTING.md` — roteiro manual; mantenha alinhado ao comportamento.
- `CLAUDE.md`, seção "Testing and Debugging" — comandos de log e DevTools.
- Doc-comment `///` no teste quando o caso for não óbvio (ex.: por que 800 amostras é o limiar).

## Collaboration Checklist

1. Rodar `bash scripts/verify-unit.sh` na raiz e guardar a contagem de testes que passaram. Se
   `cargo` não estiver instalado, diga isso explicitamente em vez de assumir que a suíte está verde.
2. Identificar os módulos Rust tocados pela mudança e verificar se já têm `mod tests`.
3. Escrever o teste no próprio arquivo, em `#[cfg(test)] mod tests`, com `#[tokio::test]` quando async.
4. Se o comportamento estiver preso a `AppHandle`/`State`, extrair a lógica para função pura e testar
   a função — não tente montar runtime Tauri.
5. Para bug fix, escrever o teste que falha **antes** da correção e confirmar que ele falha.
6. Rodar `bash scripts/verify-unit.sh` de novo e conferir que a contagem subiu no número esperado.
7. Para lógica de frontend: extrair para `frontend/src/lib/` e escrever o teste em
   `frontend/tests/lib/`. Escolha o estilo conscientemente — `node:assert` + `typescript` + `node:vm`
   (roda com `node <arquivo>` sem dependência extra) ou `bun:test` (exige `bun`, que **não** está
   declarado em `frontend/package.json` nem em nenhum workflow). Registre a escolha no PR.
8. Rodar `cd frontend && pnpm run lint`.
9. No relatório final, declarar o que ficou sem cobertura e por quê.

## Hand-off Notes

- **Recebe de `feature-developer` e `refactoring-specialist`**: lista de módulos tocados e do
  comportamento novo a proteger. Peça teste de caracterização **antes** de qualquer refatoração
  grande — `audio/pipeline.rs` e `api/api.rs`, os dois maiores alvos de refatoração, hoje não têm
  nenhum teste.
- **Para `code-reviewer`**: informe quais testes são novos, quais são de regressão e quais áreas do
  diff ficaram descobertas, para que a revisão saiba onde olhar com mais cuidado.
- **Para `devops-specialist`**: a lacuna estrutural aqui é o CI. Nenhum workflow roda `cargo test`,
  `clippy`, `fmt` ou `next lint`, e todos são `workflow_dispatch`. Um job que execute
  `bash scripts/verify-unit.sh` em `pull_request` é a maior melhoria de qualidade disponível neste
  repositório, e não depende de escrever um único teste novo.
- **Para `frontend-specialist`**: quando a regra de negócio estiver dentro de um componente, peça a
  extração para `src/lib/` antes de prometer teste. Sem essa extração, não há como testar.
- **Para `documentation-writer`**: entregue os números atualizados (módulos com `#[cfg(test)]`,
  total de funções de teste) para `.context/docs/testing-strategy.md`, e sinalize que `AGENTS.md`
  contém instruções de teste falsas.
