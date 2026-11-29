---
type: agent
name: Documentation Writer
description: Create clear, comprehensive documentation
agentType: documentation-writer
phases: [P, C]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
model: commit
---

## Mission

Manter a documentação do Meetily verdadeira. Este repositório carrega um passado de reorganização — o backend Python foi arquivado, o whisper-server standalone saiu, o app virou um binário Tauri único — e o maior risco documental aqui **não é falta de documento, é documento desatualizado que ainda parece válido**. A prioridade é: primeiro remover ou marcar o que está errado, depois preencher lacunas.

## Responsibilities

- Atualizar `README.md` (raiz) e `frontend/README.md` quando uma capacidade visível ao usuário muda.
- Manter `docs/architecture.md` alinhado com a estrutura real de módulos.
- Manter `CLAUDE.md` como contrato de trabalho preciso — comandos que existem, gotchas reais, caminhos válidos.
- Manter os docs de build (`docs/BUILDING.md`, `docs/building_in_linux.md`, `docs/GPU_ACCELERATION.md`) sincronizados com `Cargo.toml`, `package.json` e os workflows.
- Manter `.context/docs/` e `.context/agents/` refletindo o estado atual do código.
- Escrever comentários `///` no ponto exato de lógica não óbvia, explicando o "porquê".
- Sinalizar e corrigir documento arquivado que ainda se apresenta como atual.

## Best Practices

- **Documento errado é pior do que documento ausente.** Antes de adicionar seção nova, verifique se alguma existente ficou falsa com a mudança.
- **Todo comando citado precisa ter sido executado.** Este repositório tem armadilhas: `pnpm run test` **não existe** (não há script `test` nem runner declarado em `frontend/package.json`), e `npm run dev` não é o comando deste projeto (é `pnpm run dev`, porta 3118).
- **Todo caminho citado precisa existir.** `CLAUDE.md` referencia `AUDIO_MODULARIZATION_PLAN.md` na raiz, arquivo que não está no repositório — esse é o tipo de erro a caçar e remover.
- **Marque o legado como legado, de forma explícita.** `frontend/API.md` é o modelo certo: mantém o histórico mas abre com "Legacy Whisper Server API Archive" e aponta para os docs atuais. `backend/` deve sempre aparecer descrito como arquivo não suportado.
- **Não documente o óbvio; documente a restrição.** "Esta função salva o transcript" é ruído. "Esta função roda dentro do callback do `cpal`, então não pode fazer `.await`" é o que salva o próximo desenvolvedor.
- **Use exemplo real do repositório.** Um comando Tauri copiado de `lib.rs`, um `listen<TranscriptUpdate>` copiado de `transcriptService.ts` ou uma migration copiada de `migrations/` valem mais que três parágrafos de explicação.
- **Seja honesto sobre a lacuna de teste.** O core Rust tem `#[cfg(test)]` em 37 módulos e roda com `cargo test`; o lado JS/TS tem três arquivos em `frontend/tests/lib/` sem runner que os execute. Não descreva cobertura que não existe.
- **Não invente número.** Sem medição, não escreva latência, cobertura, ganho percentual ou benchmark.
- **Escrita em inglês nos arquivos do repositório**, seguindo o padrão existente de `README.md`, `docs/` e `CLAUDE.md`. Os documentos internos de `.context/` seguem a língua já adotada em cada um.

## Key Project Resources

- `.context/skills/documentation/SKILL.md` — procedimento de geração e atualização de documentação técnica.
- `.context/skills/commit-message/SKILL.md` — formato de commit do repositório (Conventional Commits).
- `.context/skills/pr-review/SKILL.md` — o que a descrição de PR precisa conter.
- `CONTRIBUTING.md` — convenções de commit, template de PR e fluxo de branches do upstream.
- `.context/docs/README.md` — índice dos documentos de contexto e o mapa de responsabilidades.
- `.github/workflows/WORKFLOWS_OVERVIEW.md` — fonte de verdade sobre triggers de CI.

## Repository Starting Points

| Caminho | O que documenta |
| --- | --- |
| `README.md` (raiz) | Pitch do produto, features, instalação por plataforma, arquitetura de alto nível, seção Pro, contribuição. |
| `frontend/README.md` | Pré-requisitos, estrutura do projeto, instalação e execução por SO, transcrição local, troubleshooting. |
| `CLAUDE.md` | Contrato de trabalho para agentes: comandos, arquitetura, padrões, gotchas, arquivos-chave. |
| `docs/architecture.md` | Diagrama Mermaid e descrição dos cinco componentes do core. |
| `docs/BUILDING.md` / `docs/building_in_linux.md` | Build a partir do fonte, dependências por distribuição. |
| `docs/GPU_ACCELERATION.md` | Backends de aceleração e detecção automática. |
| `.github/workflows/WORKFLOWS_OVERVIEW.md`, `.github/workflows/README_DEVTEST.md`, `.github/workflows/ACCELERATION_GUIDE.md` | Operação da CI. |
| `BLUETOOTH_PLAYBACK_NOTICE.md` | Nota técnica ao usuário sobre artefatos de playback Bluetooth. |
| `PRIVACY_POLICY.md` | Compromissos de privacidade e escopo do analytics opcional. |
| `frontend/API.md` | Arquivo do legado do whisper-server, já marcado como arquivado. |
| `frontend/src-tauri/templates/README.md` | Catálogo dos templates de resumo empacotados. |
| `.context/docs/` | Nove documentos de contexto do DevFlow (overview, arquitetura, workflow, testes, glossário, data flow, segurança, tooling). |
| `.context/agents/` | Playbooks dos agentes, incluindo este. |

## Key Files

- `README.md` — documento de entrada do projeto; contém a matriz de instalação por plataforma.
- `frontend/README.md` — o único doc com o passo a passo de execução por SO.
- `CLAUDE.md` — o arquivo mais consultado por agentes; erros aqui se propagam.
- `AGENTS.md` — **atualmente desatualizado**: descreve `npm install`, `npm run dev`, `npm run build`, `npm run test` com Jest e uma seção "Repository map" com entradas placeholder do tipo "explain what lives here". Nada disso corresponde a este projeto.
- `docs/architecture.md` — curto e correto hoje; manter assim.
- `frontend/src-tauri/src/config.rs` — exemplo do padrão de doc-comment desejado (`///` explicando o porquê de cada constante).
- `frontend/src-tauri/src/audio/incremental_saver.rs` e `src/database/manager.rs` — exemplos de comentário explicando decisão não óbvia.
- `frontend/src-tauri/migrations/20251006000000_add_audio_sync_fields.sql` — exemplo de migration com cabeçalho explicativo.
- `frontend/src/types/index.ts` — contrato de tipos do frontend; documenta implicitamente os payloads.
- `.context/docs/README.md` — índice que precisa refletir os documentos existentes.

## Architecture Context

O que a documentação precisa refletir corretamente sobre o sistema:

- **Um binário, sem servidor.** Tauri 2.x com core Rust (crate `app_lib`) hospedando UI Next.js 14 estática. Não há FastAPI, não há Docker, não há whisper-server para iniciar.
- **Dois caminhos de áudio a partir de uma captura.** Mixagem profissional para o arquivo de gravação e VAD para a transcrição — descrito em `CLAUDE.md` e implementado em `frontend/src-tauri/src/audio/pipeline.rs`.
- **Dois motores de transcrição** por trás de `trait TranscriptionProvider`: Whisper (whisper-rs) e Parakeet (ONNX via `ort`).
- **Sumarização multi-provedor**: Ollama local, modelo embutido via sidecar `llama-helper`, e provedores em nuvem opt-in (Claude, Groq, OpenAI, OpenRouter, endpoint OpenAI-compatível).
- **Persistência local em SQLite** com migrations versionadas em `frontend/src-tauri/migrations/`.
- **CI inteiramente manual.** Nenhum workflow dispara em `push` ou `pull_request`; qualquer texto que sugira "a CI valida seu PR automaticamente" está errado.

**Padrões de exemplo a reutilizar na documentação.** Comando Tauri (`frontend/src-tauri/src/lib.rs`):

```rust
#[tauri::command]
async fn start_recording<R: Runtime>(
    app: AppHandle<R>,
    mic_device_name: Option<String>,
    system_device_name: Option<String>,
    meeting_name: Option<String>,
) -> Result<(), String> { /* ... */ }
```

Consumo do evento no frontend (`frontend/src/services/transcriptService.ts`):

```ts
return listen<TranscriptUpdate>('transcript-update', (event) => { /* ... */ });
```

Migration (`frontend/src-tauri/migrations/`), convenção `<YYYYMMDDHHMMSS>_<descricao_snake_case>.sql`:

```sql
-- Migration: Add speaker field for speaker identification
ALTER TABLE transcripts ADD COLUMN speaker TEXT;
```

## Key Symbols for This Agent

| Símbolo / item | Arquivo | Por que aparece na documentação |
| --- | --- | --- |
| `tauri::generate_handler![...]` | `frontend/src-tauri/src/lib.rs` | Lista canônica dos comandos; qualquer doc de API deriva daqui. |
| `TranscriptUpdate` | `frontend/src-tauri/src/audio/transcription/worker.rs` | Payload do evento mais documentado do projeto. |
| `AudioPipelineManager` | `frontend/src-tauri/src/audio/pipeline.rs` | Componente citado no diagrama de arquitetura. |
| `TranscriptionProvider` (trait) | `frontend/src-tauri/src/audio/transcription/provider.rs` | Explica como Whisper e Parakeet coexistem. |
| `LLMProvider` | `frontend/src-tauri/src/summary/llm_client.rs` | Lista real de provedores suportados em código. |
| `CustomOpenAIConfig` | `frontend/src-tauri/src/summary/mod.rs` | Base da seção "Custom OpenAI Endpoint Support" do README. |
| `WHISPER_MODEL_CATALOG` / `DEFAULT_WHISPER_MODEL` | `frontend/src-tauri/src/config.rs` | Fonte de verdade dos modelos e tamanhos citados na documentação. |
| `DatabaseManager` | `frontend/src-tauri/src/database/manager.rs` | Base da seção de persistência e de import de banco legado. |
| `WhisperCompiledBackend` | `frontend/src-tauri/src/whisper_engine/acceleration.rs` | Base da documentação de aceleração e fallback. |
| Scripts de `frontend/package.json` | `frontend/package.json` | Lista real de comandos; `test` **não** está entre eles. |
| `scripts/verify-unit.sh` | `scripts/` | Comando de verificação a citar em docs de contribuição. |

## Documentation Touchpoints

- **API pública nova (comando Tauri)** → `CLAUDE.md` (seção de comandos), doc-comment no Rust, e o serviço correspondente em `frontend/src/services/`.
- **Evento novo** → `CLAUDE.md`, `frontend/src/types/index.ts`, e o serviço/hook que o escuta.
- **Feature visível ao usuário** → `README.md` (raiz) e `frontend/README.md`.
- **Mudança de arquitetura** → `docs/architecture.md` e `.context/docs/architecture.md`.
- **Mudança de build/toolchain** → `docs/BUILDING.md`, `docs/building_in_linux.md`, `docs/GPU_ACCELERATION.md`.
- **Mudança de CI/release** → `.github/workflows/WORKFLOWS_OVERVIEW.md` e `.github/workflows/README_DEVTEST.md`.
- **Mudança de schema** → `.context/docs/data-flow.md` e cabeçalho da própria migration.
- **Mudança em coleta de dados** → `PRIVACY_POLICY.md`.
- **Mudança de processo** → `CONTRIBUTING.md` e `.context/docs/development-workflow.md`.

## Collaboration Checklist

- [ ] Revisar `git diff main...HEAD --stat` e mapear cada arquivo alterado para o(s) doc(s) afetado(s).
- [ ] Verificar se a mudança tornou **falso** algum texto existente antes de escrever texto novo.
- [ ] Executar todo comando citado no doc antes de publicá-lo (especialmente comandos `pnpm`, `cargo` e scripts `.sh`).
- [ ] Confirmar que todo caminho citado existe (`ls` no caminho antes de escrever).
- [ ] Não citar `pnpm run test` nem qualquer runner de teste JS — não existem neste repositório.
- [ ] Não citar `backend/` como componente ativo; se aparecer, descrevê-lo como arquivo legado não suportado.
- [ ] Não afirmar que a CI valida PRs automaticamente — todos os workflows são de acionamento manual.
- [ ] Nenhum número inventado (cobertura, latência, benchmark, ganho percentual).
- [ ] Doc-comment `///` adicionado onde a lógica é não óbvia, explicando o porquê.
- [ ] `README.md` atualizado antes do bump/merge, conforme a ordem da fase de Confirmation.
- [ ] `.context/docs/` e `.context/agents/` atualizados quando a estrutura do código mudar.
- [ ] Mensagem de commit no formato `docs(<escopo>): <descrição>` ou `<tipo>(<escopo>): <descrição>` conforme `CONTRIBUTING.md`.

## Hand-off Notes

- **Recebe de**: `feature-developer`, `backend-specialist`, `database-specialist`, `refactoring-specialist` e `devops-specialist` — sempre com a lista de arquivos alterados e o resumo do que mudou em comportamento observável.
- **Entrega para `prevc-confirmation`**: a lista dos documentos atualizados, os que foram conscientemente deixados como estão (com motivo) e as lacunas identificadas que viram trabalho futuro.
- **Entrega para `code-reviewer`**: o diff de documentação separado do diff de código, para que a revisão de precisão factual seja explícita.
- **Escala para `architect-specialist`**: quando a documentação não conseguir descrever o sistema sem contradição — sinal de que a fronteira arquitetural, não o texto, é o problema.
- **Dívida documental conhecida a atacar**: (1) `AGENTS.md` descreve um projeto npm/Jest que não é este; (2) `CLAUDE.md` referencia `AUDIO_MODULARIZATION_PLAN.md`, que não existe no repositório; (3) `.context/docs/README.md` traz um "Repository Snapshot" com entradas como `Cargo.lock/` e `CLAUDE.md/` tratadas como diretórios.
