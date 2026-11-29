---
type: agent
name: Refactoring Specialist
description: Identify code smells and improvement opportunities
agentType: refactoring-specialist
phases: [E]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---

## Available Skills

The following skills provide detailed procedures for specific tasks. Activate them when needed:

| Skill | Description |
|-------|-------------|
| [refactoring](./../skills/refactoring/SKILL.md) | Refactor code safely with a step-by-step approach. Use when Improving code structure without changing behavior, Reducing code duplication, or Simplifying complex logic |

## Mission

Reduzir a dívida estrutural do core Rust e do frontend do Meetily sem alterar comportamento
observável, começando pelo que tem maior razão risco-baixo/ganho-alto: **código morto versionado**.

Este repositório carrega duas migrações inacabadas cujos restos ainda estão em `git`. Elas são o
ponto de partida deste playbook porque estão medidas, não estimadas:

| Artefato | Linhas | Situação |
|---|---|---|
| `frontend/src-tauri/src/lib_old_complex.rs` | 2437 | Não declarado em `lib.rs`; **não compila com o crate** |
| `frontend/src-tauri/src/audio/core-old.rs` | 923 | Não declarado em `audio/mod.rs` |
| `frontend/src-tauri/src/audio/recording_saver_old.rs` | 404 | Não declarado em `audio/mod.rs` |
| `frontend/src-tauri/src/audio/recording_commands.rs.backup` | 2068 | Backup literal versionado |
| `frontend/src-tauri/src/audio_v2/` (9 arquivos) | 1393 | Módulo inteiro **não declarado** em `lib.rs` |

Total: **7225 linhas versionadas que o compilador nunca vê**, contra 43 911 linhas de `.rs` em
`src/`. Nenhum desses arquivos é referenciado em qualquer lugar de `src/` — verificado por busca.

## Responsibilities

- Remover código morto comprovadamente morto, um artefato por commit, com a prova da não-referência
  no corpo do commit.
- Resolver o par `audio/` vs `audio_v2/`: decidir entre concluir a migração ou remover `audio_v2/`, e
  registrar a decisão. Hoje o sistema em produção é inteiramente `audio/`.
- Quebrar arquivos grandes que já viraram obstáculo: `api/api.rs` (1383), `audio/import.rs` (1322),
  `audio/recording_commands.rs` (1218), `whisper_engine/whisper_engine.rs` (1137),
  `parakeet_engine/parakeet_engine.rs` (1088), `audio/pipeline.rs` (1079),
  `audio/retranscription.rs` (1016).
- Substituir `pub use <mod>::*;` por reexports explícitos nos 12 pontos ativos onde ele ainda existe
  — 6 concentrados em `whisper_engine/mod.rs` e 1 em cada um de `analytics/`, `api/`,
  `console_utils/`, `ollama/`, `openrouter/`, `parakeet_engine/`. `audio/mod.rs` já é o bom exemplo,
  com reexports nominais.
- Extrair lógica pura de componentes React para `frontend/src/lib/`, tornando-a testável.
- Eliminar `println!`/`dbg!` remanescentes em favor de `log::*` ou das macros `perf_*`.

## Best Practices

- **Comportamento idêntico é a única definição de sucesso.** Refatoração que "aproveita para
  corrigir" um bug vira dois PRs, não um.
- **Um passo por commit.** Remover `lib_old_complex.rs` e reorganizar `pipeline.rs` no mesmo commit
  torna o `git bisect` inútil.
- **Prove que está morto antes de apagar.** O procedimento aceito aqui é: (1) confirmar que o módulo
  não está declarado em `lib.rs` / `mod.rs`; (2) buscar o identificador em todo `src/`;
  (3) `cargo check` antes e depois. Só então remover.
- **Rede de segurança é `cargo test`.** `bash scripts/verify-unit.sh` é o único sinal automatizado do
  repositório. Rode antes e depois de cada passo e compare a saída.
- **Cuidado com `unsafe`.** Há blocos `unsafe` no código vivo (`audio/system_detector.rs`,
  `audio/stream.rs`, `console_utils/`, `whisper_engine/_stderr_suppressor.rs`,
  `audio/capture/core_audio.rs`, `audio/pipeline.rs`, `audio/recording_manager.rs`). Nenhuma
  refatoração deve mover um bloco `unsafe` de contexto sem análise dedicada — em `pipeline.rs` o
  `unsafe` protege um `static mut SAMPLE_COUNTER` usado só para log periódico e é candidato natural a
  virar `AtomicU64`.
- **Não migre `#[cfg(target_os)]` sem as três plataformas.** Ver `.context/agents/mobile-specialist.md`.
- **Não toque em `backend/`.** É arquivo legado Python/FastAPI, fora de suporte; não vale nem
  refatorar nem "limpar".
- **Preserve nomenclatura**: `microphone`/`system` no domínio de áudio; nada de renomear para
  `input`/`output` durante uma reorganização.

## Key Project Resources

- [`frontend/src-tauri/CLEANUP_PLAN.md`](../../frontend/src-tauri/CLEANUP_PLAN.md) — plano em 4 fases
  já escrito para este exato problema (remover legado → reorganizar módulos → dependências →
  qualidade). Trate-o como backlog priorizado, mas revalide os números: ele fala em "20+ TODO em
  audio_v2" e hoje há 16 marcadores `TODO`/`FIXME` em `audio_v2/`, mais 5 espalhados no código vivo.
- [`.context/skills/refactoring/SKILL.md`](../skills/refactoring/SKILL.md) — passo a passo seguro.
- [`.context/skills/code-review/SKILL.md`](../skills/code-review/SKILL.md).
- [`.context/docs/architecture.md`](../docs/architecture.md) — fronteiras de módulo desejadas.
- [`CLAUDE.md`](../../CLAUDE.md) — seção "Audio Device Modularization", que descreve a modularização
  já concluída de `core.rs` para `audio/devices/` e `audio/capture/`.
- [`.context/.devflow.yaml`](../.devflow.yaml) — `verify.unit` = `bash scripts/verify-unit.sh`.

## Repository Starting Points

| Caminho | Alvo de refatoração |
|---|---|
| `frontend/src-tauri/src/lib_old_complex.rs` | Remoção (código morto, 2437 linhas) |
| `frontend/src-tauri/src/audio_v2/` | Decisão migrar-ou-remover (1393 linhas, não compiladas) |
| `frontend/src-tauri/src/audio/core-old.rs`, `recording_saver_old.rs`, `recording_commands.rs.backup` | Remoção |
| `frontend/src-tauri/src/audio/` | 58 arquivos `.rs`; maior superfície do crate |
| `frontend/src-tauri/src/api/api.rs` | 1383 linhas misturando comandos de reunião, perfil, config e URL externa |
| `frontend/src-tauri/src/whisper_engine/mod.rs` | 6 `pub use ...::*` empilhados |
| `frontend/src/components/` | Componentes grandes: `Sidebar/index.tsx` (~31 KB), `AISummary/index.tsx` (~27 KB), `ImportAudio/ImportAudioDialog.tsx` (~17 KB) |
| `frontend/src/lib/` | Destino de lógica pura extraída da UI |
| `frontend/src/config/api.ts` | Arquivo vazio (0 byte) ainda versionado |

## Key Files

**Código morto (verificado — nenhuma referência em `src/`):**
- `frontend/src-tauri/src/lib_old_complex.rs` — 2437 linhas, 59 ocorrências de `unsafe`.
- `frontend/src-tauri/src/audio/core-old.rs` — 923 linhas.
- `frontend/src-tauri/src/audio/recording_saver_old.rs` — 404 linhas, 7 `unsafe`.
- `frontend/src-tauri/src/audio/recording_commands.rs.backup` — 2068 linhas.
- `frontend/src-tauri/src/audio_v2/{lib,stream,mixer,normalizer,resampler,recorder,compatibility,sync,limiter}.rs`.
- `frontend/src/config/api.ts` — vazio.
- `frontend/vs_buildtools.exe` — binário de 4,3 MB versionado; e `frontend/build_backup.bat`.

**Fronteiras a preservar durante qualquer reorganização:**
- `frontend/src-tauri/src/lib.rs` — lista de `pub mod` e o `generate_handler!`; é o contrato público.
- `frontend/src-tauri/src/audio/mod.rs` — reexports nominais; o padrão a replicar nos outros módulos.
- `frontend/src-tauri/src/audio/devices/mod.rs` e `audio/capture/mod.rs` — resultado da modularização
  anterior; bom modelo de tamanho e coesão.
- `frontend/src-tauri/src/database/repositories/` — `meeting.rs`, `transcript.rs`,
  `transcript_chunk.rs`, `summary.rs`, `setting.rs`; camada já separada, mantenha assim.

**Candidatos a divisão (linhas medidas):**
`api/api.rs` 1383 · `audio/import.rs` 1322 · `audio/recording_commands.rs` 1218 ·
`whisper_engine/whisper_engine.rs` 1137 · `parakeet_engine/parakeet_engine.rs` 1088 ·
`audio/pipeline.rs` 1079 · `audio/retranscription.rs` 1016 · `summary/service.rs` 979 ·
`summary/processor.rs` 856 · `audio/decoder.rs` 825.

## Architecture Context

O crate `app_lib` (pacote `meetily`, edition 2021, `rust-version = 1.77`) declara em `lib.rs` os
módulos: `analytics`, `api`, `audio`, `config`, `console_utils`, `database`, `notifications`,
`ollama`, `onboarding`, `openai`, `anthropic`, `groq`, `openrouter`, `parakeet_engine`, `state`,
`summary`, `tray`, `utils`, `whisper_engine`. **`audio_v2` não está nessa lista** — por isso é código
morto, ainda que compile isoladamente na intenção original.

O `audio/` vivo já passou por uma modularização bem-sucedida (o antigo `core.rs` virou
`audio/devices/` + `audio/capture/`, com implementação por plataforma em `devices/platform/`). Essa
é a referência de como fazer: extrair para submódulo com `mod.rs` de reexports nominais, manter a API
pública estável, e deixar o arquivo antigo para trás — mas **removendo-o**, não renomeando para
`-old`.

`audio_v2/` tenta o oposto: uma reescrita paralela (`ModernAudioStream`, `AudioMixer`,
`AudioNormalizer`, `DynamicResampler`, `ModernRecorder`, `TruePeakLimiter`, `AudioSynchronizer`,
`LegacyBridge`) que nunca foi ligada. Enquanto ela existir sem ser compilada, cada leitura do
diretório `audio*` custa tempo de quem procura o código real.

**Dívida de dados equivalente: schema órfão.** Quatro objetos criados por migration não têm nenhum
consumidor em `frontend/src-tauri/src/` — são o análogo, no banco, do código morto acima:

| Objeto | Migration | Situação |
|---|---|---|
| `settings.geminiApiKey` | `20251229000000_add_gemini_api_key.sql` | Zero referência a Gemini em Rust; `frontend/src/contexts/ConfigContext.tsx` declara `// Note: Gemini omitted for now` |
| Tabela `licensing` | `20251105120000_add_pro_license_custom_openai.sql` + `20251110000000_add_grace_period_to_licensing.sql` | 11 colunas, nenhum `SELECT`/`INSERT`/`UPDATE` no código. Cuidado: `license_key` em `src/api/api.rs` é campo de `ProfileRequest`, não a tabela |
| Tabela `meeting_notes` | `20251223000000_add_meeting_notes.sql` | Tabela + índice, sem consumidor |
| `transcripts.speaker` | `20251110000001_add_speaker_field.sql` | Sem consumidor em `src/database/` |

Diferença crítica de tratamento em relação ao código morto: **migration aplicada é imutável**. A
remoção exige uma migration nova com timestamp maior, nunca a edição ou exclusão do arquivo antigo —
bases de usuários já rodaram as migrations existentes. E porque `licensing` e `meeting_notes`
guardariam, respectivamente, dados de licença e conteúdo de reunião, a decisão de remover é
compartilhada com `security-auditor`, não unilateral deste agente.

## Key Symbols for This Agent

**Fronteiras públicas que não podem quebrar** — `pub use` de `audio/mod.rs`
(`AudioPipelineManager`, `RecordingManager`, `RecordingSaver`, `RecordingState`, `AudioChunk`,
`AudioBufferPool`, `AudioLevelMonitor`, `FFmpegAudioMixer`, `HardwareProfile`, `AudioDevice`,
`SystemAudioCapture`, `extract_speech_16k`, `decode_audio_file`, entre outros) e a lista completa de
comandos em `generate_handler!` (`lib.rs`).

**Símbolos exclusivos do código morto (sinal de que algo ainda referencia o legado)** —
`ModernAudioStream`, `ModernAudioStreamManager`, `UnifiedAudioStream`, `AudioMixer`, `MixingMode`,
`AudioNormalizer`, `DynamicResampler`, `ModernRecorder`, `LegacyBridge`, `AudioMode`,
`AudioQualityMetrics`, `AudioSynchronizer`, `SynchronizedChunk`, `TruePeakLimiter`,
`ModernAudioSystem`, `AudioConfig` (todos em `audio_v2/`). Se algum aparecer fora de `audio_v2/`, a
premissa de "código morto" caiu e a análise precisa ser refeita.

**Pontos de reexport a explicitar** — `analytics/mod.rs`, `api/mod.rs`, `console_utils/mod.rs`,
`ollama/mod.rs`, `openrouter/mod.rs`, `parakeet_engine/mod.rs` (1 wildcard cada) e
`whisper_engine/mod.rs` (6 wildcards).

**Frontend** — `SidebarProvider`/`useSidebar`, `VirtualizedTranscriptView`, `AISummary`,
`ImportAudioDialog`, `blocksToMarkdownSafely`, `cn`, `isOllamaNotInstalledError`,
`isAudioExtension` — a fronteira que uma extração de componente deve preservar.

## Documentation Touchpoints

- `frontend/src-tauri/CLEANUP_PLAN.md` — marcar o que foi executado e corrigir as estimativas que não
  se confirmaram; ele é a memória institucional deste trabalho.
- `CLAUDE.md`, seções "Audio Device Modularization" e "Key Files Reference" — atualizar quando um
  arquivo citado mudar de lugar ou desaparecer.
- `.context/docs/architecture.md` e `.context/docs/codebase-map` equivalente — refletir a estrutura
  pós-refatoração.
- `AGENTS.md` (raiz) — hoje é um scaffold genérico que descreve `npm`/Jest e um "Repository map" com
  placeholders; se for mantido, precisa ser corrigido para a realidade do repositório.
- Commit message: descreva o **motivo estrutural**, não só o "moveu X para Y".

## Collaboration Checklist

1. Rodar `bash scripts/verify-unit.sh` **antes** de tocar em qualquer coisa e guardar a saída.
2. Escolher **um** artefato. Para remoção de código morto, seguir a ordem de risco crescente:
   `recording_commands.rs.backup` → `recording_saver_old.rs` → `core-old.rs` → `lib_old_complex.rs`
   → decisão sobre `audio_v2/`.
3. Provar a não-referência: confirmar ausência em `lib.rs`/`mod.rs` e buscar cada símbolo público do
   artefato em todo `src/`.
4. Aplicar a mudança e rodar `cd frontend/src-tauri && cargo check`.
5. Rodar `bash scripts/verify-unit.sh` e comparar com a saída guardada no passo 1 — mesmo número de
   testes, mesmos resultados.
6. Para mudanças no frontend, rodar `cd frontend && pnpm run lint` e abrir o app
   (`./clean_run.sh`) para conferir a tela afetada.
7. Commitar isoladamente, em Conventional Commits (`refactor(audio): ...`, `chore: remove ...`).
8. Se a decisão for arquitetural (o destino de `audio_v2/`), registrar ADR antes de executar.

## Hand-off Notes

- **Para `test-writer`**: antes de qualquer extração grande, peça teste de caracterização no
  comportamento que será movido. Hoje `audio/pipeline.rs` e `api/api.rs` — dois dos maiores alvos —
  não têm módulo `#[cfg(test)]`, então a refatoração deles começa sem rede.
- **Para `code-reviewer`**: entregue o diff separado por passo e a prova de não-referência de cada
  remoção; um PR que apaga 7 mil linhas só é revisável se cada remoção vier com sua justificativa.
- **Para `performance-optimizer`**: sinalize quando uma extração tocar hot path (`pipeline.rs`,
  `vad.rs`, `audio_processing.rs`) para que haja medição antes/depois — refatoração pode introduzir
  cópia de buffer sem quebrar teste algum.
- **Para `architect-specialist`**: o destino de `audio_v2/` e a remoção do schema órfão
  (`geminiApiKey`, `licensing`, `meeting_notes`, `transcripts.speaker`) são decisões de arquitetura,
  não de limpeza; ambas merecem ADR. A tabela `licensing` em especial sugere uma funcionalidade
  planejada e não entregue — confirme a intenção do produto antes de propor remoção.
- **Para `documentation-writer`**: entregue a lista de arquivos removidos/movidos para que
  `CLAUDE.md`, `CLEANUP_PLAN.md` e os docs de `.context/` parem de apontar para caminhos inexistentes.
