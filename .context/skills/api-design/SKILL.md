---
type: skill
name: Api Design
description: Design RESTful APIs following best practices. Use when Designing new API endpoints, Restructuring existing APIs, or Planning API versioning strategy
skillSlug: api-design
phases: [P, R]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---
## Workflow

No Meetily **não existe API HTTP**. A superfície de API do produto é o **IPC do Tauri**: comandos
`#[tauri::command]` (frontend → Rust, request/response) e eventos `app.emit` / `listen` (Rust →
frontend, push assíncrono). O FastAPI em `backend/` é arquivo legado e **não** deve ser estendido
nem documentado como API atual.

1. **Escolha a forma certa.** Comando quando o frontend pergunta e espera resposta agora
   (`is_recording`, `api_get_api_key`). Evento quando o Rust tem algo a contar em tempo real e o
   frontend não sabe quando (`transcript-update`, `import-progress`, `audio-levels`).
2. **Defina o contrato como struct Rust.** Payload de comando/evento é uma struct
   `#[derive(Serialize, Deserialize)]` — nada de `serde_json::json!` inline para payloads que o
   frontend vai tipar. Compare `TranscriptUpdate` (struct, em `audio/transcription/worker.rs`) com
   `recording-saved` (json! solto em `audio/recording_saver.rs`): a primeira é tipável, a segunda não.
3. **Nomeie segundo a convenção do módulo.** Comandos de áudio em `audio/recording_commands.rs`;
   de transcrição com prefixo do engine (`whisper_*`, `parakeet_*`); de persistência com prefixo
   `api_*` em `api/api.rs`. Eventos são `kebab-case` com o substantivo primeiro
   (`recording-started`, `transcription-error`, `model-download-progress`).
4. **Erro é sempre `Result<T, String>`** no limite do comando. Converta `anyhow`/`sqlx::Error` com
   `.map_err(|e| format!("...: {}", e))` e escreva a mensagem para o usuário final, não para o
   compilador.
5. **Registre em `generate_handler!`.** Comando não registrado em `frontend/src-tauri/src/lib.rs`
   simplesmente não existe para o frontend — e o erro só aparece em runtime.
6. **Espelhe o tipo no TypeScript.** Não há codegen: `TranscriptUpdate` existe duas vezes, em
   `audio/transcription/worker.rs` e em `frontend/src/types/index.ts`. Alterar um lado sem o outro
   compila nos dois e quebra silenciosamente em runtime.
7. **Exponha via service, não via `invoke` cru no componente.** `frontend/src/services/`
   (`recordingService`, `transcriptService`, `configService`, `storageService`) é a fronteira: o
   componente chama o service, o service chama `invoke`/`listen`.
8. **Toda assinatura de `listen` precisa de `unlisten`.** Contrato de evento inclui o ciclo de vida.

## Examples

**Comando: par Rust ↔ TypeScript real (start recording com dispositivos)**

```rust
// frontend/src-tauri/src/lib.rs
#[tauri::command]
async fn start_recording_with_devices_and_meeting<R: Runtime>(
    app: AppHandle<R>,
    mic_device_name: Option<String>,
    system_device_name: Option<String>,
    meeting_name: Option<String>,
) -> Result<(), String> { /* delega para audio::recording_commands */ }

// registro obrigatório, mesmo arquivo:
.invoke_handler(tauri::generate_handler![
    start_recording,
    stop_recording,
    is_recording,
    start_recording_with_devices_and_meeting,
    // ...
])
```

```typescript
// frontend/src/services/recordingService.ts
async startRecordingWithDevices(
  micDeviceName: string | null,
  systemDeviceName: string | null,
  meetingName: string
): Promise<void> {
  return invoke('start_recording_with_devices_and_meeting', {
    mic_device_name: micDeviceName,
    system_device_name: systemDeviceName,
    meeting_name: meetingName
  });
}
```

Note dois detalhes reais: os argumentos vão em **snake_case** (o repositório não usa a conversão
automática camelCase do Tauri — siga o que já está lá), e a nomenclatura é sempre
`microphone`/`system`, nunca `input`/`output`.

**Evento: contrato tipado dos dois lados (`transcript-update`)**

```rust
// frontend/src-tauri/src/audio/transcription/worker.rs
#[derive(Debug, Serialize, Deserialize, Clone)]
pub struct TranscriptUpdate {
    pub text: String,
    pub timestamp: String,      // wall-clock, só para exibição
    pub source: String,
    pub sequence_id: u64,
    pub chunk_start_time: f64,  // campo legado, mantido por compatibilidade
    pub is_partial: bool,
    pub confidence: f32,
    pub audio_start_time: f64,  // segundos desde o início da gravação
    pub audio_end_time: f64,
    pub duration: f64,
}

if let Err(e) = app_clone.emit("transcript-update", &update) {
    error!("Worker {}: Failed to emit transcript update: {}", worker_id, e);
}
```

```typescript
// frontend/src/services/transcriptService.ts
async onTranscriptUpdate(callback: (update: TranscriptUpdate) => void): Promise<UnlistenFn> {
  return listen<TranscriptUpdate>('transcript-update', (event) => {
    callback(event.payload);
  });
}
```

O `TranscriptUpdate` de `frontend/src/types/index.ts` repete campo a campo a struct Rust. Ao
adicionar um campo, mexa nos dois arquivos **no mesmo commit** — não há verificação automática.

**Comando de leitura com estado compartilhado (`AppState` + SQLite)**

```rust
// frontend/src-tauri/src/api/api.rs
#[tauri::command]
pub async fn api_get_api_key<R: Runtime>(
    _app: AppHandle<R>,
    state: tauri::State<'_, AppState>,
    provider: String,
    _auth_token: Option<String>,
) -> Result<String, String> {
    match SettingsRepository::get_api_key(&state.db_manager.pool(), &provider).await {
        Ok(key) => Ok(key.unwrap_or_default()),
        Err(e) => Err(e.to_string()),
    }
}
```

O parâmetro `_auth_token` existe em toda a família `api_*` como resquício do backend FastAPI e é
ignorado. **Não replique** esse parâmetro em comandos novos.

## Quality Bar

- Comando novo aparece em três lugares no mesmo PR: definição Rust, `generate_handler!` em
  `lib.rs`, e wrapper em `frontend/src/services/`.
- Payload de evento consumido pelo frontend é struct `Serialize`, não `serde_json::json!` ad-hoc.
- Mensagem de erro de comando é acionável para o usuário (siga `AudioError::user_message()` em
  `audio/recording_state.rs`: "Microphone permission denied", não "Err(2)").
- Struct Rust e `interface` TypeScript alterados juntos; campos removidos viram comentário
  `// campo legado` antes de sumirem (ver `chunk_start_time`).
- Comando que faz I/O é `async` e nunca bloqueia a thread do Tauri.
- Todo `listen` registrado tem `unlisten` chamado no cleanup do `useEffect`.
- Nenhum endpoint novo em `backend/app/main.py` — aquele código é arquivo, não API.
- Estado do Rust nunca é lido por polling quando um evento resolveria; `useRecordingStateSync`
  ainda faz polling de 1 s em `is_recording` — é dívida conhecida, não modelo a copiar.

## Resource Strategy

- `scripts/` só se você precisar de um verificador determinístico do contrato — por exemplo, um
  script que compara os comandos declarados com `#[tauri::command]` contra a lista dentro de
  `generate_handler!` em `lib.rs`. Enquanto isso for revisão manual, não crie o script.
- `references/` só se a lista completa de comandos e eventos crescer a ponto de não caber aqui.
  Hoje o inventário canônico é lido direto de `lib.rs` (bloco `generate_handler!`) e dos serviços
  em `frontend/src/services/` — mantenha essa fonte única.
- `assets/` não se aplica: esta skill não produz artefato final.
- Não duplique aqui o que já está em `.context/docs/architecture.md` e `.context/docs/data-flow.md`;
  referencie.
