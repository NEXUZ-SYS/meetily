---
type: skill
name: Documentation
description: Generate and update technical documentation. Use when Documenting new features or APIs, Updating docs for code changes, or Creating README or getting started guides
skillSlug: documentation
phases: [P, C]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---
## Workflow

A documentação do Meetily vive em quatro lugares com públicos diferentes. Escrever no lugar errado
é o defeito mais comum — o segundo é deixar doc antiga contradizendo o código.

| Onde | Público | O que entra |
|---|---|---|
| `README.md` (raiz) | usuário final | instalação por SO, features visíveis, comparativo Pro |
| `docs/*.md` | quem vai buildar ou contribuir | `BUILDING.md`, `building_in_linux.md`, `GPU_ACCELERATION.md`, `architecture.md` |
| `CLAUDE.md` + `.context/` | agentes e devs novos | arquitetura, convenções, mapa de módulos |
| doc comment (`///`, TSDoc) | quem chama a função | contrato, argumentos, retorno, armadilha |

1. **Identifique o público antes de escrever uma linha.** Instrução de build de GPU não vai no
   README; feature visível ao usuário não vai em `.context/`.
2. **Documente o "por quê" e a armadilha.** O código já mostra o "o quê". O valor está em explicar
   por que o resampler é persistente entre chunks, ou por que `_auth_token` existe nos comandos
   `api_*` e é ignorado.
3. **Documente todo contrato IPC novo.** Comando ou evento novo precisa de doc comment na definição
   Rust e de TSDoc no wrapper em `frontend/src/services/`.
4. **Migration se autodocumenta pelo cabeçalho.** Toda migration do repo começa com comentários
   `--` explicando propósito e domínio de valores; siga.
5. **Cheque o código antes de citá-lo — inclusive contra o comentário vizinho.** Em
   `audio/pipeline.rs` o comentário diz "Use 50ms windows for mixing" mas o código define
   `window_ms = 600.0`, e a struct chama-se `ProfessionalAudioMixer` embora o doc comment dela diga
   "Simple audio mixer without aggressive ducking". Documente o **código**, e corrija o comentário
   mentiroso no mesmo PR.
6. **Remova doc obsoleta em vez de deixá-la envelhecer.** `backend/` é arquivo legado: não escreva
   documentação nova sobre ele nem descreva seus endpoints como API atual.
7. **Atualize junto, no mesmo PR.** Doc que atrasa um PR sempre vira doc errada.
8. **Não invente número.** Nada de percentual de cobertura, latência ou benchmark que você não
   mediu neste repositório.

## Examples

**Doc comment de função Rust — padrão real de `summary/llm_client.rs`**

```rust
/// # Arguments
/// * `client` - Reqwest HTTP client (reused for performance)
/// * `provider` - The LLM provider to use
/// * `model_name` - The specific model to use (e.g., "gpt-4", "claude-3-opus")
/// * `api_key` - API key for the provider (not needed for Ollama)
/// * `ollama_endpoint` - Optional custom Ollama endpoint (defaults to localhost:11434)
/// * `cancellation_token` - Optional token to cancel the request
///
/// # Returns
/// The generated summary text or an error message
pub async fn generate_summary(/* ... */) -> Result<String, String>
```

O doc registra o *default* (`localhost:11434`) e a exceção (`not needed for Ollama`) — exatamente o
que o leitor não deduz da assinatura.

**TSDoc de service — padrão real de `frontend/src/services/recordingService.ts`**

```typescript
/**
 * Start recording with device configuration and meeting name
 * @param micDeviceName - Microphone device name (null for default)
 * @param systemDeviceName - System audio device name (null for none)
 * @param meetingName - Meeting name/title
 * @returns Promise<void>
 */
async startRecordingWithDevices(
  micDeviceName: string | null,
  systemDeviceName: string | null,
  meetingName: string
): Promise<void>
```

O valor está em `null for default` versus `null for none`: dois parâmetros do mesmo tipo com
semânticas diferentes para `null`.

**Cabeçalho de migration — padrão real de `20251110000001_add_speaker_field.sql`**

```sql
-- Migration: Add speaker field for speaker identification
-- This adds a speaker column to transcripts table to store which audio source the transcript came from
-- Values: 'mic' for microphone, 'system' for system audio

ALTER TABLE transcripts ADD COLUMN speaker TEXT;
```

Três linhas cobrem o que o `ALTER TABLE` não diz: propósito, tabela afetada e **domínio de valores**
da coluna nova. Sem a terceira linha, o próximo dev grava `'microphone'`.

**Comentário inline que vale a pena** — explica uma decisão contraintuitiva, em `audio/pipeline.rs`:

```rust
// Use zero-padding (silence) to prevent repetition artifacts
// Zero-padding is inaudible at 48kHz sample rate
padded.resize(self.window_size_samples, 0.0);
```

Sem ele, alguém "otimiza" para last-sample-hold e reintroduz o artefato.

## Quality Bar

- Público identificado e documento colocado na camada certa (README / `docs/` / `.context/` /
  doc comment).
- Todo caminho, comando e nome de símbolo citado foi verificado no repositório antes de escrever.
- Comando ou evento IPC novo documentado dos dois lados (Rust e service TypeScript).
- Migration nova com cabeçalho `--` cobrindo propósito, tabela e domínio de valores.
- Exemplo de código copiado do repositório, não inventado — e válido para o código atual.
- Doc contraditória com o código corrigida ou removida no mesmo PR; nenhuma deixada "para depois".
- Nenhuma métrica não medida (cobertura, latência, ganho de performance) afirmada.
- Nenhuma documentação nova descrevendo `backend/` como parte suportada do produto.
- Instrução de build citada bate com os scripts que existem em `frontend/` (`clean_run.sh`,
  `clean_build.sh`, `build-gpu.sh`, `dev-gpu.sh`, `package-app.sh` e as variantes `.bat`) e com os
  scripts declarados em `frontend/package.json`.

## Resource Strategy

- `scripts/` não se justifica hoje: não há geração de documentação no fluxo do projeto (nenhum
  rustdoc publicado, nenhum typedoc), e criar um gerador sem consumidor é manutenção morta.
- `references/` só se o mapa "que doc mora onde" crescer além da tabela do Workflow. `docs/` já tem
  33 arquivos; se ganhar um índice, ele vive em `docs/`, não aqui.
- `assets/` não se aplica — capturas de tela e GIFs do produto ficam em `docs/`, referenciados pelo
  README.
- Antes de criar arquivo novo em `docs/`, verifique se o conteúdo pertence a `BUILDING.md`,
  `building_in_linux.md`, `GPU_ACCELERATION.md` ou `architecture.md`, que já existem.
