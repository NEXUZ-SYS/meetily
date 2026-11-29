---
type: skill
name: Security Audit
description: Review code and infrastructure for security weaknesses. Use when Reviewing code for security vulnerabilities, Assessing authentication/authorization, or Checking for OWASP top 10 issues
skillSlug: security-audit
phases: [R, V]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---
## Workflow

O Meetily não tem servidor, sessão nem autenticação de usuário — o OWASP Top 10 de aplicação web
quase não se aplica. O modelo de ameaça real é o de um **app desktop que grava conversas
confidenciais e guarda credenciais de terceiros no disco do usuário**. As perguntas certas são:
o que o app grava, onde grava, o que sai da máquina, e o que um processo local com acesso ao
diretório do usuário consegue ler.

O diretório `backend/` (FastAPI, Docker, whisper-server) é **arquivo legado obsoleto**. O CORS
aberto e a ausência de autenticação daquele código não são achados de segurança do produto atual —
não os reporte como se fossem. Se for auditado algo ali, a conclusão correta é "código morto,
candidato a remoção", não "vulnerabilidade a corrigir".

1. **Segredos em repouso.** As chaves de API dos provedores de LLM vivem em **texto claro** no
   SQLite local: colunas `openaiApiKey`, `anthropicApiKey`, `groqApiKey`, `ollamaApiKey`,
   `openRouterApiKey`, `geminiApiKey` e o blob JSON `customOpenAIConfig` (que embute um `apiKey`)
   na tabela `settings`; mais `whisperApiKey`, `deepgramApiKey`, `elevenLabsApiKey` em
   `transcript_settings`; e a tabela `licensing` com `license_key` e `encrypted_key`. O arquivo é
   `meeting_minutes.sqlite` no app data dir (`DatabaseManager::new_from_app_handle`), sem cifra.
   Audite: quem mais tem leitura desse diretório, e se o backup do usuário o inclui. Repare que
   parte desse schema é **órfã** — `settings.geminiApiKey`, as tabelas `meeting_notes` e
   `licensing` e a coluna `transcripts.speaker` não têm nenhum consumidor em Rust. Superfície de
   armazenamento sem consumidor é risco sem contrapartida: candidata a remoção, não a proteção.
2. **Segredos em trânsito.** `summary/llm_client.rs` monta o header (`Bearer` para a maioria,
   `x-api-key` para Claude). Verifique que nenhuma chave é logada, que erros de provedor não ecoam
   o header, e que endpoints customizados (`custom_openai_endpoint`, `ollama_endpoint`) não
   permitem downgrade silencioso para HTTP em destino externo.
3. **Dado de reunião nos logs.** Transcrição é o dado mais sensível do produto. Confira se algum
   `info!`/`warn!` imprime texto transcrito ou nome de reunião em nível que sobrevive a release —
   `perf_debug!`/`perf_trace!` somem, `log::info!` não.
4. **Superfície de comandos Tauri.** Todo `#[tauri::command]` é chamável por qualquer JS carregado
   no webview. Comandos que leem ou escrevem arquivo por caminho recebido do frontend
   (`read_audio_file`, `save_transcript` em `lib.rs`) precisam de análise de traversal: hoje aceitam
   caminho arbitrário. Audite se o caminho vem sempre de diálogo nativo ou se pode ser construído.
5. **Capabilities e CSP.** `frontend/src-tauri/tauri.conf.json` concede `fs:read-all` e
   `fs:write-all` à janela principal, além do `fs:scope` limitado a `$APPDATA/*` e do
   `assetProtocol` com escopo `$APPDATA/**`. `read-all`/`write-all` anulam na prática a intenção do
   escopo — esse é o achado de configuração mais relevante do projeto.
6. **Rede permitida.** O `connect-src` do CSP libera `'self'`, `http://localhost:11434` (Ollama),
   `http://localhost:5167`, `http://localhost:8178` e `https://api.ollama.ai`. Note que o CSP
   governa o **webview**; chamadas feitas pelo Rust (`reqwest`) não passam por ele. Auditar rede
   exige olhar os dois caminhos.
7. **Atualização automática.** O updater usa chave pública minisign e aponta para
   `github.com/Zackriya-Solutions/meeting-minutes/releases/latest/download/latest.json`. Em um fork,
   confirme se esse é o canal desejado — o app se atualiza a partir do upstream, não do fork.
8. **Telemetria.** `analytics/commands.rs` inicializa PostHog com `enabled: true` e uma chave de
   projeto embutida no binário. Chave de ingestão PostHog é pública por design, então **não** é
   vazamento de credencial; o ponto de auditoria é de privacidade: o que é enviado, se há consenso
   explícito antes do `init_analytics`, e se nome de reunião ou transcrição jamais entram nas
   propriedades de evento.
9. **Dependências.** `cargo audit` no core Rust e `pnpm audit` em `frontend/` — nenhum dos dois roda
   em CI hoje, então é passo manual.
10. **Classifique e escreva.** Severidade + caminho real + correção proposta. Sem prova de
    exploração, o item é "risco", não "vulnerabilidade".

## Examples

**Achado real de configuração — escopo de filesystem anulado**

```markdown
### Alto — capabilities concedem acesso total ao filesystem
Arquivo: frontend/src-tauri/tauri.conf.json (capability "main")

A capability da janela principal inclui, entre outras:
  "fs:read-all", "fs:write-all"
ao lado de um fs:scope restrito a "$APPDATA/*".

Efeito: qualquer código executando no webview (incluindo dependência de frontend
comprometida) pode ler e escrever qualquer arquivo acessível ao usuário. O
fs:scope declarado não restringe nada enquanto read-all/write-all estiverem
presentes.

Correção proposta: remover "fs:read-all" e "fs:write-all", manter apenas as
permissões granulares realmente usadas (fs:allow-app-read, fs:allow-app-write,
fs:allow-download-read, fs:allow-download-write) e o fs:scope. Validar depois:
importar áudio, salvar gravação, exportar transcrição.
```

**Padrão que parece injeção e não é — leia antes de reportar**

`database/repositories/setting.rs` monta SQL com `format!`, o que dispara o reflexo de "SQL
injection". Não é:

```rust
// frontend/src-tauri/src/database/repositories/setting.rs
let api_key_column = match provider {
    "openai" => "openaiApiKey",
    "ollama" => "ollamaApiKey",
    "groq" => "groqApiKey",
    "claude" => "anthropicApiKey",
    "openrouter" => "openRouterApiKey",
    "builtin-ai" => return Ok(None),
    _ => return Err(sqlx::Error::Protocol(format!("Invalid provider: {}", provider).into())),
};

let query = format!("SELECT {} FROM settings WHERE id = '1' LIMIT 1", api_key_column);
let api_key = sqlx::query_scalar(&query).fetch_optional(pool).await?;
```

O que entra no `format!` nunca é a entrada do usuário — é um literal escolhido por uma **allowlist**,
e o `_ =>` rejeita qualquer provedor desconhecido. Nome de coluna não pode ser parametrizado em SQL,
então allowlist é a defesa correta aqui. O que **deve** ser auditado é diferente: se alguém adicionar
um braço no match que interpole a entrada, a proteção some sem aviso. Registre isso como invariante,
não como bug.

**Achado de privacidade, com o cuidado de não exagerar**

```markdown
### Médio — telemetria ativada por padrão em produto privacy-first
Arquivo: frontend/src-tauri/src/analytics/commands.rs

init_analytics monta AnalyticsConfig com enabled: true e uma chave de projeto
PostHog embutida no binário. A chave é de ingestão (pública por design em
clientes PostHog) — não é vazamento de credencial e não deve ser reportada como tal.

O risco é de postura: o produto se posiciona como privacy-first e envia eventos
para us.i.posthog.com. Auditar:
1. Se init_analytics só é chamado após consentimento explícito registrado
   (frontend/src/lib/analytics.ts chama invoke('init_analytics') — rastrear o gatilho).
2. Se alguma propriedade de evento carrega nome de reunião, título ou trecho de
   transcrição. Nenhuma deve.
3. Se o usuário consegue desativar de forma persistente (existe o comando
   disable_analytics; confirmar que a escolha sobrevive a restart).
```

## Quality Bar

- Cada achado tem severidade, caminho de arquivo real e correção concreta e verificável.
- Achado sem prova é chamado de "risco" ou "invariante a proteger", nunca de "vulnerabilidade".
- Nenhum achado reportado contra `backend/` como se fosse produto suportado.
- Chaves de API tratadas como dado em repouso não cifrado — a recomendação considera o trade-off
  real (keychain do SO versus portabilidade do SQLite local), não só "criptografe".
- Colunas e tabelas sem consumidor identificadas e propostas para remoção, em vez de tratadas como
  superfície a endurecer.
- Nenhuma chave real, token ou trecho de transcrição colado no relatório.
- Comandos Tauri que recebem caminho de arquivo analisados quanto à origem do caminho.
- CSP e capabilities auditados juntos, com a distinção explícita entre tráfego do webview e
  tráfego do `reqwest` no Rust.
- Telemetria avaliada por privacidade (o que sai, com qual consentimento), não por "chave no
  binário".
- `cargo audit` e `pnpm audit` executados manualmente, com o resultado registrado — não há CI que
  faça isso.
- Canal do updater conferido contra a intenção do fork.

## Resource Strategy

- `scripts/` só quando a auditoria de dependências virar rotina e precisar ser determinística — um
  wrapper que rode `cargo audit` em `frontend/src-tauri` e `pnpm audit` em `frontend`. Como hoje
  nada disso roda em CI, o script só vale a pena junto com a decisão de automatizar.
- `references/` só se o inventário de segredos (colunas de `settings` e `transcript_settings`,
  arquivos gerados no app data dir) crescer além do Workflow. A fonte de verdade continua sendo
  `frontend/src-tauri/migrations/`.
- `assets/` não se aplica.
- Relatório de auditoria não fica versionado nesta pasta; vai para o PR ou para o issue tracker,
  para não deixar um mapa de fraquezas dentro do repositório.
