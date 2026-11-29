---
type: skill
name: Refactoring
description: Refactor code safely with a step-by-step approach. Use when Improving code structure without changing behavior, Reducing code duplication, or Simplifying complex logic
skillSlug: refactoring
phases: [E]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---
## Workflow

Refatorar aqui esbarra em uma restrição incômoda: **a rede de segurança é parcial**. `cargo test`
cobre 37 módulos com `#[cfg(test)]`, mas nada cobre a UI, e o caminho de áudio só é testável na
parte que já foi extraída como função pura. Portanto a primeira pergunta é sempre "essa área tem
teste?" — e, se não tiver, a primeira refatoração é a que **cria** a testabilidade.

1. **Meça a rede antes de mexer.** Rode `bash scripts/verify-unit.sh` e veja se o módulo alvo tem
   `mod tests`. Sem teste, extraia primeiro a lógica pura (passo 3) e só depois reestruture.
2. **Uma transformação por commit.** Extrair função, renomear, mover módulo e mudar assinatura são
   quatro commits, não um. O diff de refatoração precisa ser lido em minutos.
3. **Extraia a lógica pura para fora do I/O.** É o movimento de maior retorno neste código:
   `summary/processor.rs` isolou `build_chunk_summary_user_prompt` e `resolve_final_language_action`
   como funções puras e ganhou uma bateria de testes; `audio/vad.rs` isolou `get_speech_chunks`
   sobre `&[f32]` e passou a ser testável com áudio sintético. Nos dois casos o teste só existe
   porque a extração veio antes.
4. **Preserve o contrato IPC.** Renomear um `#[tauri::command]`, um evento, ou um campo de payload
   **não é refatoração** — é mudança de API que quebra o frontend em runtime, sem erro de
   compilação. Se precisar renomear, mude os três pontos no mesmo commit: Rust, `generate_handler!`
   e o service/tipo em TypeScript.
5. **Respeite o hot path.** Em `audio/pipeline.rs` e `audio/transcription/worker.rs`, extração que
   introduz alocação ou clone por janela troca legibilidade por qualidade de áudio. Prefira mover
   código para funções que recebem `&[f32]` e escrevem em buffer existente.
6. **Não reescreva enquanto refatora.** `ProfessionalAudioMixer` hoje não faz ducking apesar do
   nome (o próprio doc comment diz "Simple audio mixer without aggressive ducking"). Corrigir o
   nome é refatoração; reintroduzir ducking é feature — commits diferentes, PRs diferentes.
7. **Trate código morto como código morto — não como migração em curso.** O repositório carrega
   cinco blocos que **não compilam**, porque nenhum tem `pub mod` que os declare em `lib.rs` ou
   `audio/mod.rs`:
   `lib_old_complex.rs` (2.437 linhas), `audio/recording_commands.rs.backup` (2.068 linhas,
   extensão que o rustc ignora), `audio/core-old.rs`, `audio/recording_saver_old.rs` e o diretório
   `audio_v2/` (9 arquivos, zero referências no crate). Nada disso é uma reescrita em andamento
   para a qual valha migrar código: é resíduo. Remover é a refatoração de menor risco e maior ganho
   de legibilidade disponível — em commit próprio, com justificativa, já que o `git log` preserva o
   conteúdo.
8. **Verifique o comportamento, não só a compilação.** `cargo check` passar não significa que o
   evento continua chegando. Rode `bash scripts/verify-unit.sh` e, para áreas sem teste, uma sessão
   manual com o ambiente registrado.

## Examples

**Extrair para tornar testável — o padrão que funcionou em `summary/processor.rs`**

Antes, a decisão de idioma vivia dentro do fluxo assíncrono que chama o LLM: impossível testar sem
rede. Depois, virou função pura sobre um enum:

```rust
// frontend/src-tauri/src/summary/processor.rs
enum FinalLanguageAction {
    ReturnEnglish,
    NormalizeEnglish,
    Translate(&'static str),
}

fn resolve_final_language_action(
    summary_language: Option<&str>,
    detected_transcript_language: Option<&str>,
) -> FinalLanguageAction { /* ... */ }
```

E os testes ficaram triviais, cobrindo as combinações que antes só apareciam em produção:

```rust
#[test]
fn english_target_with_non_english_transcript_normalizes_to_english() {
    assert_eq!(
        resolve_final_language_action(Some("en"), Some("ja")),
        FinalLanguageAction::NormalizeEnglish
    );
}

#[test]
fn non_english_target_uses_translation_flow() {
    assert_eq!(
        resolve_final_language_action(Some("fr"), Some("ja")),
        FinalLanguageAction::Translate("French")
    );
}
```

Sequência de commits que produz isso com segurança:

```
1. refactor(summary): extract language decision into pure function   # sem mudar comportamento
2. test(summary): cover language decision matrix                     # rede de segurança
3. refactor(summary): simplify the async summary flow                # agora sim, protegido
```

**Renomeação que atravessa o IPC — tudo em um commit, nunca fatiado**

```rust
// frontend/src-tauri/src/lib.rs — definição
#[tauri::command]
async fn get_transcription_status() -> TranscriptionStatus { /* ... */ }

// mesmo arquivo — registro (esquecer aqui não gera erro de compilação)
.invoke_handler(tauri::generate_handler![ get_transcription_status, /* ... */ ])
```

```typescript
// frontend/src/services/transcriptService.ts — consumidor
async getTranscriptionStatus(): Promise<TranscriptionStatus> {
  return invoke<TranscriptionStatus>('get_transcription_status');
}
```

Três lugares, um commit. Fatiar em dois deixa `main` com um estado que compila e não funciona.

**Refatoração estrutural com precedente no repo**

A modularização do subsistema de áudio já aconteceu: `audio/devices/` foi separado em `discovery`,
`microphone`, `speakers`, `configuration` e `platform/{windows,macos,linux}.rs`, com `audio/mod.rs`
declarando cada peça explicitamente. Use isso como modelo para os arquivos que hoje concentram
demais — `api/api.rs` (1.383 linhas), `audio/recording_commands.rs` (1.218) e `audio/pipeline.rs`
(1.079). Mova por responsabilidade, um módulo por commit, mantendo os `pub use` de compatibilidade
até o último passo.

Uma ressalva que essa modularização deixou: `audio/capture/microphone.rs` ficou como stub vazio, e a
captura realmente usada por `audio/recording_manager.rs` está em `audio/stream.rs`
(`AudioStream`, `AudioStreamManager`). Antes de mover código "para o lugar certo", confirme qual
arquivo o crate de fato compila — o nome do módulo aqui não é garantia.

## Quality Bar

- Antes de qualquer edição, sabe-se se o alvo tem `mod tests` e `bash scripts/verify-unit.sh` está
  verde no ponto de partida.
- Uma transformação por commit; nada de "refatorei e já aproveitei para corrigir".
- Nenhuma mudança de comportamento embutida em commit de refatoração — se o comportamento muda,
  o tipo do commit não é `refactor`.
- Contrato IPC preservado, ou alterado inteiro (Rust + `generate_handler!` + TypeScript) em um
  commit único.
- Hot path de áudio sem alocação ou clone novos por janela.
- Módulo movido é declarado explicitamente em `mod.rs`; nada fica órfão.
- Remoção de código morto vai em commit separado, com o motivo na mensagem.
- Área sem teste automatizado: sessão manual descrita no PR com SO, dispositivos e modelo usados.
- `bash scripts/verify-unit.sh` e `pnpm run lint` verdes no final.

## Resource Strategy

- `scripts/` não se justifica: não há ferramenta de refatoração automatizada no projeto, e
  `cargo check` / `cargo test` / `pnpm run lint` já são a verificação disponível.
- `references/` só se surgir um plano de decomposição de longo prazo para os arquivos grandes; hoje
  o precedente vivo é a estrutura de `audio/devices/`, que se lê direto no código.
- `assets/` não se aplica.
- Não crie arquivo `*.backup` nem `*_old*.rs` ao refatorar — o repositório já demonstra o custo
  disso. O histórico do git é o backup.
