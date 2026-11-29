---
type: skill
name: Test Generation
description: Generate comprehensive test cases for code. Use when Writing tests for new functionality, Adding tests for bug fixes (regression tests), or Improving test coverage for existing code
skillSlug: test-generation
phases: [E, V]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---
## Workflow

**Estado real dos testes neste repositório — leia antes de escrever qualquer teste:**

- O **único sinal automatizado** é `cargo test` no core Rust, invocado pelo contrato DevFlow como
  `bash scripts/verify-unit.sh` (o script faz `cd frontend/src-tauri && exec cargo test`).
- No Rust há testes inline `#[cfg(test)]` em **37 módulos**, concentrados em `audio/`,
  `summary/`, `whisper_engine/` e `onboarding.rs`. As `[dev-dependencies]` disponíveis são
  `tempfile`, `infer`, `criterion`, `memory-stats`, `strsim`, `futures` e `tracing-subscriber`.
- No lado JS/TS **não existe test runner declarado**. `frontend/package.json` não tem script `test`
  e não declara `bun`, `vitest` nem `jest`. Os três arquivos em `frontend/tests/lib/` estão
  **órfãos** nesse sentido: `blocknote-markdown.test.ts` e `summary-language-preferences.test.js`
  importam de `bun:test` (runtime não declarado no projeto) e
  `onboarding-summary-model.test.mjs` é um script Node que compila TypeScript via `vm` e
  `node:assert`. Nenhum deles roda por um comando documentado do repositório.
- **Nenhum workflow de CI roda testes.** Todos os arquivos de `.github/workflows/` são
  `workflow_dispatch` ou `workflow_call`; `pr-main-check.yml` só valida o formato da versão.
- Consequência prática: **cobertura de UI é essencialmente inexistente** e não há gate automático.
  Não afirme percentuais de cobertura — ninguém os mede aqui.
- **A toolchain Rust pode não estar instalada na máquina de trabalho.** Confirme com
  `which cargo` antes de prometer verificação; sem `cargo`/`rustup`, `bash scripts/verify-unit.sh`
  não roda e o inventário de testes acima só pode ser lido estaticamente
  (`grep -rl "cfg(test)" frontend/src-tauri/src`). Nunca declare uma suíte "verde" sem ter visto a
  saída do comando.

Com isso posto:

1. **Pergunte primeiro se o alvo é testável.** Se depende de dispositivo de áudio, de GPU ou de
   rede, ele não é testável como está. Extraia a decisão pura antes — é o caminho que tornou
   `audio/vad.rs` e `summary/processor.rs` testáveis.
2. **Escreva o teste onde o código mora.** A convenção é `mod tests` no fim do próprio arquivo, com
   `use super::*;`. Não há diretório `tests/` de integração no crate Rust.
3. **Prefira teste de decisão a teste de valor absoluto** quando a saída depende de um modelo
   (Silero VAD, Whisper). Compare estratégias, verifique monotonicidade, invariantes e limites — não
   "deve encontrar exatamente 6 segmentos".
4. **Gere a entrada, não a leia do disco.** `audio/vad.rs` tem `generate_test_audio_with_speech`
   justamente para não depender de arquivo. Quando precisar de arquivo, use `tempfile::tempdir()`
   como `summary/metadata.rs` faz.
5. **Cubra a matriz de configuração** onde o produto tem combinações reais: backend compilado versus
   GPU detectada em runtime (`whisper_engine/acceleration.rs`), idioma alvo versus idioma detectado
   (`summary/processor.rs`), provedor de LLM versus formato de header.
6. **Regressão de bug vira teste** sempre que a lógica for determinística; quando não for, o motivo
   fica escrito no PR.
7. **Rode direcionado durante o desenvolvimento** (`cd frontend/src-tauri && cargo test vad`), e
   `bash scripts/verify-unit.sh` inteiro antes de abrir o PR. O primeiro build é lento: o `build.rs`
   compila whisper.cpp e baixa o binário do FFmpeg.
8. **Se for escrever teste JS/TS, resolva o runner primeiro.** Adicionar mais um arquivo em
   `frontend/tests/lib/` sem script que o execute aumenta a dívida em vez de reduzir. A decisão
   pendente é: declarar um runner em `frontend/package.json` (e alinhar os três arquivos existentes
   a ele) ou remover os órfãos. Escolher um runner é mudança de infraestrutura e merece PR próprio.

## Examples

**Teste de invariante, não de valor mágico** — `audio/vad.rs` verifica progresso monotônico e
segmentos válidos em vez de fixar uma contagem que o modelo pode mudar:

```rust
// frontend/src-tauri/src/audio/vad.rs
#[test]
fn test_vad_large_file_progress() {
    let audio = generate_test_audio_with_speech(120.0, 16000);
    assert!(audio.len() > 960_000, "Audio should be large enough to trigger chunked processing");

    let mut progress_updates = Vec::new();
    let segments = get_speech_chunks_with_progress(&audio, 2000, |progress, segments| {
        progress_updates.push((progress, segments));
        true // não cancela
    }).expect("Processing failed");

    assert!(!segments.is_empty(), "Expected at least one speech segment");
    assert!(
        segments.iter().all(|s| !s.samples.is_empty() && s.end_timestamp_ms > s.start_timestamp_ms),
        "Expected all speech segments to contain audio with positive duration"
    );
    assert_eq!(progress_updates.last().map(|(p, _)| *p), Some(100));
    assert!(progress_updates.windows(2).all(|pair| pair[0].0 < pair[1].0));
}
```

O comentário no próprio teste explica por que não se afirma a contagem: "The synthetic signal is not
real speech, so Silero may merge it into one long segment."

**Matriz de configuração** — `whisper_engine/acceleration.rs` testa a combinação backend compilado ×
GPU detectada, que é exatamente onde os bugs de aceleração aparecem:

```rust
// frontend/src-tauri/src/whisper_engine/acceleration.rs
#[test]
fn acceleration_vulkan_backend_ignores_runtime_cuda_flash_attention() {
    let params = whisper_context_acceleration_for(
        WhisperCompiledBackend::Vulkan,
        GpuType::Cuda,
        PerformanceTier::High,
    );

    assert_eq!(params.compiled_backend, WhisperCompiledBackend::Vulkan);
    assert!(params.use_gpu);
    assert!(!params.flash_attn);
}
```

**Estado em disco com `tempfile`** — `summary/metadata.rs` monta o cenário em diretório temporário
em vez de depender de fixture versionada:

```rust
// frontend/src-tauri/src/summary/metadata.rs
#[test]
fn summary_language_missing_field_returns_none() {
    let dir = tempfile::tempdir().unwrap();
    std::fs::write(
        dir.path().join("metadata.json"),
        serde_json::to_string_pretty(&json!({ "version": "1.0", "meeting_id": "meeting-123" })).unwrap(),
    ).unwrap();

    assert_eq!(read_summary_language_from_metadata(dir.path()).unwrap(), None);
}
```

**Nome de teste que descreve a regra** — o estilo dominante em `summary/` é frase declarativa, não
`test_foo_1`:

```rust
// frontend/src-tauri/src/summary/processor.rs
#[test]
fn english_target_with_non_english_transcript_normalizes_to_english() { /* ... */ }

#[test]
fn failed_english_normalization_falls_back_to_original_markdown() { /* ... */ }
```

**Comandos**

```bash
bash scripts/verify-unit.sh                 # raiz do repo — o contrato DevFlow
cd frontend/src-tauri && cargo test         # equivalente direto
cd frontend/src-tauri && cargo test vad     # só os testes cujo nome casa com "vad"
cd frontend/src-tauri && cargo test -- --nocapture   # ver os println! dos testes de áudio
```

Não existe `pnpm run test`. Se você digitou isso, o comando falha — não é esquecimento de
documentação, é ausência de runner.

## Quality Bar

- Teste vive em `mod tests` no próprio arquivo, com `use super::*;`.
- Nome do teste descreve a regra verificada, em frase declarativa.
- Entrada gerada no próprio teste ou montada em `tempfile::tempdir()`; nenhuma dependência de
  arquivo externo ou de dispositivo.
- Saída de modelo (VAD, Whisper, LLM) verificada por invariante, faixa ou comparação — nunca por
  igualdade a um valor mágico.
- Matriz de configuração coberta quando existir (backend × GPU, idioma alvo × idioma detectado,
  provedor × header).
- Correção de bug determinístico acompanha teste de regressão; quando não for determinístico, o
  motivo está escrito no PR.
- `bash scripts/verify-unit.sh` verde antes de abrir o PR — não há CI que rode por você.
- "Testes passam" só é afirmado com a saída do comando à vista; se a toolchain não estiver
  instalada, isso é declarado como não verificado, não presumido.
- Nenhuma afirmação de cobertura, threshold ou benchmark que não tenha sido medida neste repo.
- Nenhum arquivo novo em `frontend/tests/lib/` sem que exista um runner declarado que o execute.

## Resource Strategy

- `scripts/` já existe no lugar certo: `scripts/verify-unit.sh`, na raiz do repositório, é o
  contrato de verificação declarado em `.context/.devflow.yaml`. Não duplique um wrapper aqui.
- `references/` só se a lista de módulos testados e das lacunas conhecidas crescer além do Workflow;
  a fonte de verdade é `grep -rl "cfg(test)" frontend/src-tauri/src`.
- `assets/` não se aplica — fixtures de áudio não entram no repositório; gere sinal sintético, como
  `generate_test_audio_with_speech` faz.
- A maior lacuna do projeto (nenhum runner JS/TS, nenhum teste executado em CI) não se resolve dentro
  desta skill: é decisão de infraestrutura sobre `frontend/package.json` e `.github/workflows/`.
  Registre a lacuna como lacuna em vez de contorná-la com scripts locais.
