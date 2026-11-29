---
type: skill
name: Feature Breakdown
description: Break down features into implementable tasks. Use when Planning new feature implementation, Breaking large tasks into smaller pieces, or Creating implementation roadmap
skillSlug: feature-breakdown
phases: [P]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---
## Workflow

Feature no Meetily raramente cabe em uma camada. A decomposição útil segue a **espinha vertical**
que o produto já usa: SQLite → repositório Rust → comando/evento Tauri → registro no handler →
service TypeScript → contexto/hook → componente. Fatiar por camada horizontal ("primeiro todo o
backend") produz semanas sem nada demonstrável.

1. **Marque as fronteiras que a feature atravessa.** Persistência? Áudio? Transcrição? Resumo/LLM?
   UI? Cada fronteira cruzada é uma tarefa com contrato próprio.
2. **Comece pela migration, se houver estado novo.** É a coisa mais barata de acertar cedo e a mais
   cara de corrigir depois que já rodou na base de um usuário. Nome:
   `<YYYYMMDDHHMMSS>_<descricao_snake_case>.sql`, com timestamp maior que o do último arquivo em
   `frontend/src-tauri/migrations/`.
3. **Feche o contrato IPC como tarefa própria.** Definir a struct do payload, o comando, o evento e
   o tipo TypeScript espelhado antes de implementar a lógica destrava frontend e backend em
   paralelo.
4. **Separe o que depende de hardware do que é lógica pura.** Detecção de dispositivo, captura e
   inferência exigem máquina real; segmentação, parsing, construção de prompt e decisão de idioma
   são puros e testáveis com `cargo test`. Transformar a lógica pura em tarefa isolada é o que
   torna a feature verificável.
5. **Considere plataforma como eixo de fatiamento** quando houver captura de áudio ou permissão
   envolvida: `audio/devices/platform/{windows,macos,linux}.rs` são implementações independentes, e
   a tarefa "macOS" pode entregar antes de "Windows".
6. **Ordene por dependência real, não por conforto.** O que destrava mais gente vai primeiro.
7. **Escreva o critério de aceite como comando executável ou observação verificável.** "Passa
   `bash scripts/verify-unit.sh`", "aparece na lista de dispositivos com o mic desconectado",
   "sobrevive a restart do app" — não "funciona bem".
8. **Marque riscos onde o repositório já é frágil:** hot path de áudio (`audio/pipeline.rs`),
   sincronização de timestamp entre gravação e transcrição, e comportamento com Bluetooth.

## Examples

**Espinha vertical de uma feature de provedor de LLM** (modelada no caminho completo que o
OpenRouter percorreu: migration `20250920155811_add_openrouter_api_key.sql` → `database/models.rs`
→ `database/repositories/setting.rs` → `LLMProvider::OpenRouter` em `summary/llm_client.rs` → UI)

```
## Feature: adicionar um provedor de LLM ao seletor de resumo

### T1 — Migration: coluna da chave
frontend/src-tauri/migrations/<TS>_add_<provider>_api_key.sql
  ALTER TABLE settings ADD COLUMN <provider>ApiKey TEXT;
  (com cabeçalho -- explicando propósito, como nas migrations existentes)
Aceite: app sobe em base existente sem erro de migrate; coluna presente no
        meeting_minutes.sqlite do app data dir.
Depende de: nada.
ATENÇÃO: T1 sozinha não entrega nada. Ver "fatia que parou no meio", abaixo.

### T2 — Persistência: modelo e repositório reconhecem o provedor
frontend/src-tauri/src/database/models.rs
  Campo novo com #[sqlx(rename = "<provider>ApiKey")] e #[serde(rename = ...)],
  como o openRouterApiKey já faz.
frontend/src-tauri/src/database/repositories/setting.rs
  Novo braço no match de SettingsRepository::get_api_key
  (o match é allowlist — provedor não listado retorna erro, por design).
Aceite: grava e lê a chave do provedor novo; provedor desconhecido continua
        retornando erro.
Depende de: T1.

### T3 — Cliente: rota HTTP e headers do provedor
frontend/src-tauri/src/summary/llm_client.rs — novo braço em generate_summary,
  definindo api_url e header de autenticação (Bearer, ou header próprio como o
  x-api-key usado pelo Claude).
Aceite: geração de resumo ponta a ponta com chave real; erro de chave inválida
        chega ao usuário com mensagem legível.
Depende de: T2.

### T4 — Contrato para o frontend
frontend/src/services/configService.ts — provedor entra na union de
  ModelConfig['provider'].
Aceite: `pnpm run lint` limpo; nenhum `as any` para contornar a union.
Depende de: T2 (pode correr em paralelo com T3).

### T5 — UI: seleção e entrada da chave
frontend/src/contexts/ConfigContext.tsx (providerApiKeys) + frontend/src/app/settings/page.tsx.
Aceite: selecionar o provedor, salvar a chave, reiniciar o app, chave persiste.
Depende de: T4.

### T6 — Documentação
README.md (lista de provedores) + doc comment de generate_summary.
Aceite: nenhuma doc citando a lista antiga de provedores.
Depende de: T3, T5.

### Paralelismo
T3 e T4 correm juntos depois de T2. T6 fecha.

### Risco
A união de provedores aparece em três lugares sem verificação cruzada: a union
TypeScript, o match do repositório e o match do llm_client. Esquecer um deles
compila e falha em runtime — T2/T3/T4 devem sair no mesmo PR.
```

**Fatia que parou no meio — o custo real de entregar só a T1**

O Gemini é o contraexemplo vivo no repositório. A migration
`20251229000000_add_gemini_api_key.sql` existe e cria `settings.geminiApiKey`, mas **não há uma
única referência a Gemini no código Rust** — nem em `database/models.rs`, nem no match de
`SettingsRepository::get_api_key`, nem em `LLMProvider`. No frontend, o único vestígio é um
comentário em `frontend/src/contexts/ConfigContext.tsx`:

```typescript
// Note: Gemini omitted for now - add when UI support is added
```

Resultado: uma coluna que roda em toda base de usuário, aparece em backup e não tem consumidor.
Não é o único caso — a tabela `meeting_notes`, a tabela `licensing` e a coluna
`transcripts.speaker` também foram criadas por migration e não têm consumidor em Rust.

A lição de decomposição é direta: **T1 nunca é uma entrega**. Se a fatia vertical não chega pelo
menos até T3 (o dado sendo lido e usado), o resultado é schema órfão — custo permanente de migração
sem benefício. Ao planejar, ou a espinha vai até o consumidor, ou a migration espera.

**Fatiamento por determinismo — extrair o testável antes de tocar no hardware**

Quando a feature toca áudio, a primeira tarefa é isolar a decisão pura. `audio/vad.rs` é o modelo:
`get_speech_chunks` e `get_speech_chunks_with_progress` recebem `&[f32]` e não sabem nada de
dispositivo, então os testes geram áudio sintético e rodam em `cargo test`. Do mesmo modo,
`summary/processor.rs` isolou `build_chunk_summary_user_prompt` e `resolve_final_language_action`
como funções puras — e por isso a lógica de idioma tem teste, enquanto a chamada ao LLM não tem.

Fatie assim: **(a)** função pura + testes → **(b)** integração com o stream/dispositivo →
**(c)** UI. O critério de aceite de (a) é `cargo test`; o de (b) é sessão manual documentada com
ambiente descrito.

## Quality Bar

- Cada tarefa entrega valor observável ou destrava outra explicitamente nomeada.
- Toda tarefa que muda estado persistido começa por uma migration com timestamp válido — e o plano
  leva essa migration até ter consumidor, senão ela não é planejada ainda (ver o caso Gemini).
- Contrato IPC (struct Rust + tipo TypeScript + registro em `generate_handler!`) tratado como uma
  tarefa, não espalhado por três.
- Lógica pura separada de código dependente de hardware, com a parte pura entregando teste
  `#[cfg(test)]`.
- Critério de aceite é comando ou observação verificável, nunca adjetivo.
- Dependências entre tarefas declaradas; oportunidades de paralelismo apontadas.
- Riscos de plataforma (macOS/Windows/Linux, Bluetooth, permissões) nomeados quando existirem.
- Nenhuma tarefa presume mudanças em `backend/`.
- Feature que altera o mesmo conceito em vários pontos sem verificação cruzada é sinalizada como
  risco e agrupada em um PR só.

## Resource Strategy

- `scripts/` não se justifica: decomposição é atividade de julgamento, não execução determinística.
- `references/` só se surgir um catálogo estável de espinhas verticais por tipo de feature
  (provedor de LLM, dispositivo de áudio, campo de reunião). Enquanto forem dois ou três exemplos,
  eles cabem aqui.
- `assets/` não se aplica: esta skill produz plano, não artefato entregável.
- O plano resultante pertence ao fluxo PREVC e ao PR, não a esta pasta de skill — não crie arquivos
  de plano dentro de `.context/skills/`.
