---
type: doc
name: security
description: Security policies, authentication, secrets management, and compliance requirements
category: security
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---

# Security

## Threat Model

Meetily é um app desktop de usuário único, sem servidor próprio e sem autenticação de
usuário. Isso muda o modelo de ameaça relevante:

- **Não se aplica**: autenticação/autorização multiusuário, CSRF, SQL injection remota,
  rate limiting, gestão de sessão.
- **Se aplica**: dados de reunião sensíveis em repouso no disco do usuário; chaves de API
  de terceiros armazenadas localmente; permissões de captura de mídia (microfone, áudio
  do sistema); superfície de IPC entre o webview e o core Rust; integridade do canal
  de atualização; vazamento acidental por telemetria ou por logs.

O adversário realista é: **outro processo/usuário na mesma máquina**, **um pacote npm/crate
comprometido**, ou **um erro nosso que faça dado de reunião sair do dispositivo**.

## Data At Rest

Nada é criptografado pela aplicação. Tudo depende da criptografia de disco do sistema
operacional (FileVault, BitLocker, LUKS).

| Artefato | Local | Sensibilidade |
| --- | --- | --- |
| Banco SQLite | `<app_data_dir>/meeting_minutes.sqlite` (+ `-wal`, `-shm`) | **alta** — transcripts, resumos, chaves de API |
| Áudio da reunião (WAV) | `~/Movies/meetily-recordings` (macOS), `%USERPROFILE%\Music\meetily-recordings` (Windows), `~/Documents/meetily-recordings` (Linux) | **alta** |
| Checkpoints de áudio | `<pasta da reunião>/.checkpoints/` | **alta** |
| `metadata.json` / `transcripts.json` | pasta da reunião | **alta** |
| Modelos (Whisper `.bin`, Parakeet ONNX, GGUF) | `<app_data_dir>/models/` | baixa |
| Stores do Tauri | `onboarding-status.json`, `recording_preferences.json`, `analytics.json` no app data dir | baixa |
| IndexedDB do webview | perfil do webview | **alta** — buffer de transcript para recuperação |

Consequências práticas:

- O IndexedDB (`frontend/src/services/indexedDBService.ts`) guarda transcripts fora do
  SQLite, para recuperação pós-crash. Ao implementar "apagar reunião", lembre que existem
  **três** cópias: SQLite, arquivos na pasta da reunião e IndexedDB.
- `DatabaseManager::cleanup()` faz `PRAGMA wal_checkpoint(TRUNCATE)` no shutdown; se o app
  morrer sem passar por ali, sobram `-wal`/`-shm` com conteúdo de reunião.

## Secrets Management

**Chaves de API de provedores LLM ficam em colunas `TEXT` sem criptografia**, na tabela
`settings` do SQLite local — não há keychain, DPAPI, nem `secret-service`.

Colunas envolvidas e migration que as criou:

| Coluna | Migration |
| --- | --- |
| `groqApiKey`, `openaiApiKey`, `anthropicApiKey`, `ollamaApiKey` | `20250916100000_initial_schema.sql` |
| `openRouterApiKey` | `20250920155811_add_openrouter_api_key.sql` |
| `ollamaEndpoint` | `20251010153942_add_ollama_endpoint.sql` |
| `customOpenAIConfig` (JSON com `endpoint`, `apiKey`, `model`, `maxTokens`, `temperature`, `topP`) | `20251105120000_add_pro_license_custom_openai.sql` |
| `geminiApiKey` | `20251229000000_add_gemini_api_key.sql` (coluna criada, provedor **não** implementado) |

A tabela `transcript_settings` guarda ainda `whisperApiKey`, `deepgramApiKey`,
`elevenLabsApiKey`, `groqApiKey` e `openaiApiKey`.

Acesso via `SettingsRepository` (`frontend/src-tauri/src/database/repositories/setting.rs`):
`save_api_key`, `get_api_key`, `delete_api_key`, `save_custom_openai_config`,
`get_custom_openai_config`. O mapeamento provedor→coluna é um `match` explícito
(`"openai" => "openaiApiKey"`, `"claude" => "anthropicApiKey"`, …) e **provedor desconhecido
é rejeitado** — o nome da coluna nunca vem direto do input, apesar da query ser montada
com `format!`. Mantenha esse `match` fechado ao adicionar provedores; é ele que impede
injeção pelo nome do provedor.

O comando `api::api_get_api_key` devolve a chave em claro para o webview. Ou seja: **qualquer
código executando no webview consegue ler todas as chaves**. Evite ampliar esse contrato;
prefira que o Rust use a chave internamente em vez de devolvê-la.

Regras para quem contribui:

- Nunca logue chave de API. Os logs atuais registram só o nome do provedor.
- Nunca coloque chave em código, `.env` versionado ou fixture de teste.
- Ao adicionar provedor: migration para a coluna + entrada nos dois `match` de
  `setting.rs` + variante em `LLMProvider` (`summary/llm_client.rs`) + UI de configuração.
  Faltar qualquer um deles produz o estado atual do Gemini (coluna órfã).

### Licença PRO

`20251105120000_add_pro_license_custom_openai.sql` cria a tabela `licensing` com
`license_key` (ID decifrado), `encrypted_key` (RSA + Base64), `signature_hash` (SHA-256 do
`encrypted_key`, para integridade), datas de ativação/expiração, `soft_expiry_date` e
`is_soft_expired`. `20251110000000_add_grace_period_to_licensing.sql` acrescenta
`grace_period` (default 604800 s = 7 dias).

**Importante: essa tabela é órfã nesta base de código.** Busca por `licensing`,
`encrypted_key`, `signature_hash` e `grace_period` em `frontend/src-tauri/src` não retorna
nenhuma ocorrência — não há leitura, escrita nem verificação de licença em Rust.
Só existe o schema. Ao implementar a verificação, lembre que ela rodaria **inteiramente no
cliente**, logo é controle de produto, nunca fronteira de segurança.

## Platform Permissions

O app pede permissões de mídia, que são o ponto de contato mais sensível com o SO.

**macOS** (`frontend/src-tauri/Info.plist` e `entitlements.plist`):

| Chave | Finalidade |
| --- | --- |
| `NSMicrophoneUsageDescription` | gravar o microfone |
| `NSScreenCaptureUsageDescription` | capturar áudio do sistema pelo caminho ScreenCaptureKit |
| `NSAudioCaptureUsageDescription` | Core Audio process tap (macOS 14.4+) — **é este o caminho default** |
| Entitlements | `device.audio-input`, `device.audio-output`, `device.microphone`, `device.screen-capture` |

`audio/permissions.rs` expõe `check_screen_recording_permission_command`,
`request_screen_recording_permission_command` e `trigger_system_audio_permission_command`.
Detalhe importante do código: no macOS `check_screen_recording_permission()` **retorna
sempre `true`** — o diálogo real é disparado pelo próprio `AudioHardwareCreateProcessTap`
via `cidre`. Se o usuário negar, o tap devolve **silêncio (zeros)**, não erro. Não trate
"áudio silencioso" como bug de mixagem antes de descartar permissão negada.
Quando é preciso pedir, o app abre
`x-apple.systempreferences:com.apple.preference.security`.

**Windows** — WASAPI/loopback; sem prompt formal de permissão de sistema.
**Linux** — ALSA/PulseAudio; sem prompt formal.

`entitlements.plist` **não** habilita App Sandbox; `tauri.conf.json` liga
`hardenedRuntime: true` e `macOSPrivateApi: true` (necessário para o comportamento de janela).

## Tauri IPC Surface

A fronteira de confiança do app é o `invoke_handler!` em
`frontend/src-tauri/src/lib.rs` — cerca de 150 comandos. Cada um é código privilegiado
chamável por qualquer script no webview.

Comandos que merecem atenção especial por manipularem recursos sensíveis:

| Comando | Risco |
| --- | --- |
| `read_audio_file(file_path)` | lê **qualquer** caminho do disco e devolve os bytes ao webview; não há validação de escopo |
| `save_transcript(file_path, content)` | escreve em caminho arbitrário, criando diretórios pai |
| `api_get_api_key(provider)` / `api_get_transcript_api_key` | expõem segredos ao webview |
| `api::open_external_url` | abre URL no navegador do sistema |
| `database::commands::{select_legacy_database_path, import_and_initialize_database}` | importa arquivo `.db` externo para o app data dir |
| `console_utils::show_console` | expõe console de diagnóstico |

Ao adicionar comando novo: valide e normalize caminhos, prefira `app.path()` a strings
recebidas do frontend, e não devolva segredo se puder consumir internamente.

**Capabilities declaradas** em `frontend/src-tauri/tauri.conf.json` (janela `main`):
`fs:default`, `fs:allow-read-file`, `fs:read-all`, `fs:write-all`, `fs:allow-app-read/write`,
`fs:allow-download-read/write`, `fs:scope-download`, `core:path/event/window/app/resources/menu/tray`,
`store:default`, `notification:default`, `updater:default`, `process:default`, e um
`fs:scope` limitado a `$APPDATA/*`.

> `fs:read-all` + `fs:write-all` dão ao plugin de FS acesso amplo, e o `assetProtocol`
> tem escopo `$APPDATA/**`. É a configuração mais permissiva do arquivo; restringir os
> escopos de `fs` para as pastas realmente necessárias (app data + pasta de gravações)
> é a melhoria de maior impacto disponível hoje.

## Network Surface

**CSP** (`app.security.csp` em `tauri.conf.json`):

```
default-src 'self'
style-src   'self' 'unsafe-inline'
img-src     'self' asset: https://asset.localhost data:
connect-src 'self' http://localhost:11434 http://localhost:5167
                   http://localhost:8178 https://api.ollama.ai
```

A CSP restringe apenas o **webview**. Todas as chamadas a provedores LLM e downloads de
modelo saem do **Rust** via `reqwest` e **não são cobertas por ela** — a revisão dessas
chamadas tem de ser feita no código Rust, não na CSP.

Destinos de rede reais do processo Rust:

| Destino | Origem | Condicionado a |
| --- | --- | --- |
| `huggingface.co` | download de modelos Whisper/Parakeet/GGUF | ação explícita do usuário |
| `http://localhost:11434` | Ollama local | provedor Ollama selecionado |
| `api.openai.com`, `api.anthropic.com`, `api.groq.com`, `openrouter.ai`, endpoint custom | sumarização e listagem de modelos | provedor selecionado + chave configurada |
| `https://us.i.posthog.com` | telemetria | opt-in explícito |
| GitHub Releases (`Zackriya-Solutions/meeting-minutes`) | verificação de atualização | plugin updater |
| `http://localhost:5167` | `api_get_profile` / `api_save_profile` / `api_update_profile` | **resquício do backend legado** — ver abaixo |

O `CustomOpenAIConfig` permite endpoint arbitrário (inclusive `http://`), por design:
serve para servidores OpenAI-compatíveis na rede local. Comunique ao usuário que uma URL
`http://` envia o transcript em claro.

## Telemetry

Telemetria é **opt-out por padrão** (isto é: desligada até o usuário aceitar), com dois
níveis de proteção:

1. **Consentimento no frontend** — `frontend/src/components/AnalyticsProvider.tsx` lê a
   store `analytics.json` com default `analyticsOptedIn: false` e aplica a migração
   `analyticsDefaultOffMigrationV1`, que **força `false`** em instalações antigas.
   Sem opt-in, `init_analytics` nunca é chamado e o cliente PostHog não existe
   (`ANALYTICS_CLIENT` fica `None`, e todo `track_*` retorna erro em vez de enviar).
2. **Sanitização no Rust** — `frontend/src-tauri/src/analytics/analytics.rs` define
   `SENSITIVE_ANALYTICS_KEYS` (`meeting_title`, `meeting_name`, `file_name`, `file_path`,
   `folder_path`, `path`, `source_path`, `meeting_folder_path`, `device_name`, `user_agent`
   e variantes camelCase) e `sanitize_analytics_properties` remove essas chaves antes do envio.

Ao adicionar um evento de telemetria: **acrescente qualquer chave nova potencialmente
identificadora a `SENSITIVE_ANALYTICS_KEYS`** antes de fazer o merge. A chave de projeto
do PostHog está embutida em `analytics/commands.rs` — é uma chave de ingestão pública
(write-only), não um segredo, mas não a reutilize para nada além disso.

O `PRIVACY_POLICY.md` na raiz é o compromisso público correspondente: nunca coletar
conteúdo de reunião, transcript, gravação, nome de arquivo ou título.

## Update Channel And Code Signing

- **Updater**: `plugins.updater` em `tauri.conf.json` com chave pública **minisign**
  embutida e endpoint `https://github.com/Zackriya-Solutions/meeting-minutes/releases/latest/download/latest.json`.
  A verificação de assinatura do artefato é feita pelo plugin — não desative.

  > **Decisão pendente**: o endpoint e a `pubkey` apontam para o **upstream**
  > (`Zackriya-Solutions/meeting-minutes`), não para o fork `NEXUZ-SYS/meetily`.
  > Na prática, um build do fork instalado por um usuário se **auto-atualiza para o binário
  > do upstream**, descartando as mudanças do fork. Distribuir builds próprios exige trocar
  > endpoint **e** gerar um novo par de chaves minisign. Enquanto isso não for decidido,
  > não distribua builds do fork com o updater ativo.
- **macOS**: `signingIdentity: "-"` (ad-hoc) no `tauri.conf.json`; a assinatura real
  acontece no CI (`.github/workflows/build.yml`).
- **Windows**: `signCommand` chama `frontend/src-tauri/scripts/sign-windows.ps1`;
  o workflow configura DigiCert KeyLocker.
- **Binários externos** empacotados: `binaries/llama-helper` e `binaries/ffmpeg`.
  O FFmpeg é **baixado em tempo de build** por `frontend/src-tauri/build.rs`
  (`ffmpeg::ensure_ffmpeg_binary`) — é um vetor de supply chain: qualquer mudança nessa
  origem deve ser revisada com o mesmo rigor de uma dependência.

## Legacy Backend — Not A Supported API

O diretório `backend/` (Python/FastAPI, Docker, whisper-server standalone) está
**arquivado e não é suportado**. Sua configuração de CORS aberta é contexto histórico
obsoleto, **nunca** uma API de produção. Não documente seus endpoints como interface atual,
não os use em triagem de issue e não adicione código lá.

Ainda existem dois resquícios no app suportado, que devem ser tratados como dívida:

1. `const APP_SERVER_URL: &str = "http://localhost:5167";` em
   `frontend/src-tauri/src/api/api.rs` — usado por `api_get_profile`, `api_save_profile`
   e `api_update_profile` (fluxo de perfil/licença). Sem o serviço legado rodando, esses
   comandos falham.
2. `frontend/src-tauri/config/backend_config.json`, que ainda declara
   `fastApiEndpoint: http://localhost:5167` e `whisperEndpoint: http://127.0.0.1:8178/stream`
   — os mesmos hosts liberados no `connect-src` da CSP.

Ao remover esses resquícios, estreite também a CSP.

## Open Risks And Recommendations

| Risco | Impacto | Recomendação |
| --- | --- | --- |
| Chaves de API em texto claro no SQLite | roubo local de credencial de LLM | mover para keychain do SO (`keyring`/`security-framework`/DPAPI) ou ao menos cifrar a coluna |
| `api_get_api_key` devolve segredo ao webview | XSS/dependência comprometida lê todas as chaves | manter a chave no Rust; expor só "configurada: sim/não" |
| `read_audio_file` / `save_transcript` sem escopo | leitura/escrita arbitrária a partir do webview | validar contra a pasta de gravações e o app data dir |
| `fs:read-all` + `fs:write-all` nas capabilities | amplia o dano de qualquer comprometimento do webview | restringir escopos por diretório |
| Áudio e transcript sem criptografia em repouso | exposição em máquina compartilhada ou backup | documentar a dependência de criptografia de disco; considerar SQLCipher |
| `APP_SERVER_URL` apontando para o backend legado | comandos de perfil quebrados e host legado liberado na CSP | remover ou reescrever esse fluxo |
| FFmpeg baixado no build | supply chain | fixar versão/checksum e revisar a origem |
| Endpoint custom sobre `http://` | transcript em claro na rede | avisar na UI quando o esquema não for HTTPS |
| Updater do fork apontando para o upstream | build do fork se auto-substitui pelo binário upstream | trocar endpoint + par de chaves minisign antes de distribuir |
| Tabela `licensing` sem código de verificação | falsa sensação de que há controle de licença | implementar ou remover o schema órfão |
