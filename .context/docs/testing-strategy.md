---
type: doc
name: testing-strategy
description: Test frameworks, patterns, coverage requirements, and quality gates
category: testing
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---

# Testing Strategy

## Current State (Honest Assessment)

O projeto tem uma base de testes **assimétrica**: o core Rust é razoavelmente testado por
testes unitários inline; o frontend TypeScript é essencialmente não testado; e **nenhum
workflow de CI executa testes**. Este documento descreve o que existe hoje, não um ideal.

| Camada | Situação |
| --- | --- |
| Rust (`frontend/src-tauri/src/`) | 37 arquivos com módulo `#[cfg(test)]`, **192** funções `#[test]`/`#[tokio::test]`; rodam com `cargo test` |
| TypeScript/JS (`frontend/tests/lib/`) | 3 arquivos, 2 runners diferentes, nenhum script `test` no `package.json`, nenhum runner declarado como dependência |
| UI React (`frontend/src/components/`) | sem testes |
| Integração / E2E | inexistente |
| CI | os 8 workflows são `workflow_dispatch`/`workflow_call`; nenhum roda `cargo test`, `bun test` ou `next lint` |

Nenhum número de cobertura é medido — não há `tarpaulin`, `llvm-cov`, `c8` ou threshold
configurado em lugar algum do repositório. **Não afirme cobertura sem medir.**

> **Procedência dos números acima**: as contagens de arquivos e de funções de teste vêm de
> busca estática no código-fonte (`#[cfg(test)]` e `#[test]`/`#[tokio::test]`), **não** de
> uma execução da suíte. `cargo test` é o sinal de verificação real do projeto, mas a
> toolchain Rust não estava instalada na máquina onde este documento foi escrito — portanto
> **não há aqui nenhuma afirmação sobre a suíte passar, falhar ou seu tempo de execução**.
> Rode `bash scripts/verify-unit.sh` para obter esse dado.

## Rust Unit Tests

Convenção: módulo `mod tests` com `#[cfg(test)]` no fim do próprio arquivo de produção.
`dev-dependencies` disponíveis: `tempfile`, `infer`, `criterion` (com `async_tokio`),
`memory-stats`, `strsim`, `futures`, `tracing-subscriber`.

Arquivos com testes, por área:

**Áudio (21 arquivos)** — `audio/vad.rs`, `audio/pipeline` adjacentes
(`audio/buffer_pool.rs`, `audio/common.rs`, `audio/decoder.rs`), `audio/ffmpeg_mixer.rs`,
`audio/hardware_detector.rs`, `audio/permissions.rs`, `audio/import.rs`,
`audio/retranscription.rs`, `audio/incremental_saver.rs`, `audio/device_detection.rs`,
`audio/device_monitor.rs`, `audio/diagnostics.rs`, `audio/playback_monitor.rs`,
`audio/system_audio_stream.rs`, `audio/system_audio_commands.rs`, `audio/system_detector.rs`,
`audio/capture/backend_config.rs`, `audio/capture/core_audio.rs`, `audio/devices/fallback.rs`.

**Sumarização (10 arquivos)** — `summary/processor.rs`, `summary/service.rs`,
`summary/metadata.rs`, `summary/language_detection.rs`, `summary/template_commands.rs`,
`summary/templates/{types,loader,defaults,mod}.rs`,
`summary/summary_engine/{client,commands,models}.rs`.

**Transcrição e sistema (6 arquivos)** — `whisper_engine/acceleration.rs`,
`whisper_engine/system_monitor.rs`, `ollama/metadata.rs`, `analytics/analytics.rs`,
`onboarding.rs`.

Exemplos representativos do estilo praticado:

```rust
// frontend/src-tauri/src/audio/capture/backend_config.rs
#[test]
fn test_default_backend() {
    #[cfg(target_os = "macos")]
    assert_eq!(AudioCaptureBackend::default(), AudioCaptureBackend::CoreAudio);

    #[cfg(not(target_os = "macos"))]
    assert_eq!(AudioCaptureBackend::default(), AudioCaptureBackend::ScreenCaptureKit);
}
```

```rust
// frontend/src-tauri/src/summary/templates/mod.rs
#[test]
fn test_module_integration() {
    let ids = list_template_ids();
    assert!(!ids.is_empty());
    for id in ids {
        assert!(get_template(&id).is_ok(), "Failed to load template '{}'", id);
    }
}
```

Padrões visíveis: forte uso de `#[cfg(target_os = ...)]` dentro dos testes (o mesmo teste
assere coisas diferentes por plataforma), validação de parsing/serialização, e testes de
"contrato de dados" (URLs de download de modelo, formato de template) em vez de mocks de I/O.

Rodar:

```bash
cd frontend/src-tauri
cargo test                          # tudo
cargo test --lib audio::vad         # um módulo
cargo test -- --nocapture           # ver os logs

# ou, da raiz do repositório (contrato DevFlow):
bash scripts/verify-unit.sh
bash scripts/verify-unit.sh --lib summary::processor
```

Atenção: `cargo test` compila `whisper-rs`/`ort` e, no macOS, dependências de Core Audio —
a primeira execução é lenta. Testes que dependem de hardware de áudio real são condicionados
por `cfg` ou tolerantes à ausência de dispositivo; não presuma que rodam iguais em CI headless.

## JavaScript / TypeScript Tests

Três arquivos em `frontend/tests/lib/`, e **eles não compartilham runner**:

| Arquivo | Runner | Conteúdo |
| --- | --- | --- |
| `blocknote-markdown.test.ts` | `import { ... } from "bun:test"` | 3 testes de `blocksToMarkdownSafely` (`src/lib/blocknote-markdown.ts`), incluindo fallback quando a conversão lança |
| `summary-language-preferences.test.js` | `import { ... } from "bun:test"` | 5 testes de `src/lib/summary-language-preferences.ts`; mocka `@tauri-apps/api/core` e instala um `localStorage` falso |
| `onboarding-summary-model.test.mjs` | Node puro: `node:assert/strict` + `node:vm` + `typescript` para transpilar o `.ts` em memória | 13 asserções sobre `src/lib/onboarding-summary-model.ts` |

Lacunas concretas, não hipotéticas:

- **Não há script `test` em `frontend/package.json`.** Os comandos existentes são
  `dev`, `build`, `export`, `start`, `tauri`, `tauri:dev*`, `tauri:build*` e `lint`.
- **`bun` não é dependência do projeto** — não está em `dependencies`/`devDependencies`,
  não há `bunfig.toml` e o lockfile é `pnpm-lock.yaml`. Rodar os dois arquivos `bun:test`
  exige Bun instalado globalmente na máquina do dev.
- `typescript` (usado pelo `.mjs`) **está** em `devDependencies`, então esse arquivo roda
  com o que já se instala.

Como executá-los hoje:

```bash
cd frontend
bun test tests/lib/blocknote-markdown.test.ts          # requer Bun instalado
bun test tests/lib/summary-language-preferences.test.js
node tests/lib/onboarding-summary-model.test.mjs       # só precisa de pnpm install
```

## Quality Gates

| Gate | Existe? | Onde |
| --- | --- | --- |
| Teste unitário Rust no fim da task | sim | `.context/.devflow.yaml` → `verify.unit` → `scripts/verify-unit.sh` |
| Teste JS/TS automatizado | **não** | sem script `test`, sem runner declarado |
| Lint no CI | **não** | `pnpm run lint` existe, mas nenhum workflow o chama |
| Testes no CI | **não** | nenhum dos 8 workflows executa `cargo test` |
| Type-check dedicado | parcial | `next build` roda o type-check do Next; não há script `tsc --noEmit` isolado |
| Cobertura / threshold | **não** | nenhuma ferramenta configurada |

`pr-main-check.yml` chama-se "Validation Check" mas só lê a versão de `tauri.conf.json`,
valida o formato semver e imprime a branch — não é um portão de qualidade de código,
e além disso é `workflow_dispatch` (não dispara em PR).

**A lacuna, dita sem rodeio: não existe gate automático nenhum antes do merge.**
Um PR que quebre o `cargo test`, o lint ou o build pode ser mergeado sem qualquer sinal
vermelho. A qualidade depende inteiramente de o autor rodar a verificação localmente.

## Where To Invest Next

Ordenado por relação custo/benefício para este repositório específico:

1. **Declarar um runner JS/TS e um script `test`.** Escolher Bun (dois dos três arquivos já
   usam `bun:test`) ou migrar tudo para o test runner nativo do Node (`node:test`), que
   dispensa dependência nova. Depois adicionar `"test": "..."` ao `frontend/package.json`
   e um sinal `verify.lint`/`verify.unit-js` no `.devflow.yaml`.
2. **Ligar os testes no CI.** Um workflow com gatilho `pull_request` rodando
   `bash scripts/verify-unit.sh` + `pnpm run lint` fecharia a maior lacuna atual —
   hoje nada barra um PR que quebre o `cargo test`.
3. **Cobrir o pipeline de áudio com testes determinísticos.** `AudioMixerRingBuffer` e
   `ProfessionalAudioMixer` são funções puras sobre `Vec<f32>`: dá para testar
   zero-padding, overflow, soft scaling e alinhamento de janela sem hardware nenhum.
   Hoje `audio/pipeline.rs` (48 KB, o arquivo mais crítico do sistema) **não tem
   `#[cfg(test)]`**.
4. **Testar os repositórios de banco com SQLite em memória.** `sqlx` permite
   `sqlite::memory:`; `repositories/{meeting,transcript,setting,summary}.rs` não têm testes
   e concentram SQL escrito à mão (inclusive interpolação de nome de coluna em
   `setting.rs`, que merece teste de regressão).
5. **Contract test do IPC.** Uma checagem de que todo `#[tauri::command]` do repositório
   está registrado no `invoke_handler!` de `lib.rs` evitaria a classe de bug mais silenciosa
   deste app (comando existe, mas `invoke` falha em runtime).
6. **Testar os hooks de estado do frontend** (`useRecordingStateSync`, `useTranscriptRecovery`),
   que são onde mora a lógica de sincronização com o backend.

## How To Add A Test

**Rust** — no fim do arquivo que você está mexendo:

```rust
#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn nome_descritivo_do_comportamento() {
        // arrange / act / assert
    }

    #[tokio::test]
    async fn caminho_assincrono() {
        // use tempfile::TempDir para I/O
    }
}
```

Verifique com `bash scripts/verify-unit.sh` antes de abrir o PR.

**TypeScript** — enquanto não houver runner declarado, prefira o padrão do
`onboarding-summary-model.test.mjs` (Node puro + `typescript` para transpilar), porque roda
com as dependências já instaladas. Se o projeto padronizar Bun, migre os `.mjs` para
`bun:test` e registre a decisão aqui e no `package.json`.
