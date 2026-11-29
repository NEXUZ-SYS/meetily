---
type: skill
name: Code Review
description: Review code quality, patterns, and best practices. Use when Reviewing code changes for quality, Checking adherence to coding standards, or Identifying potential bugs or issues
skillSlug: code-review
phases: [R, V]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---
## Workflow

Revisar código no Meetily é revisar **uma travessia**: quase toda mudança relevante toca Rust, o
contrato IPC e o React. Um diff que só mexe em um lado geralmente está incompleto.

1. **Entenda o caminho, não o arquivo.** Antes de comentar, responda: essa mudança está no caminho
   de gravação, no de transcrição, no de resumo, ou na persistência? Os dois primeiros são hot path
   de áudio e têm regras próprias.
2. **Verifique a travessia completa.** Comando novo precisa aparecer em três lugares (definição
   Rust, `generate_handler!` em `frontend/src-tauri/src/lib.rs`, wrapper em
   `frontend/src/services/`). Campo novo em payload de evento precisa aparecer na struct Rust
   **e** na interface de `frontend/src/types/index.ts`.
3. **Cheque o ciclo de vida de listeners.** Todo `listen(...)` no frontend precisa de `unlisten` no
   cleanup do `useEffect` e precisa lidar com a corrida entre o `await listen` e o unmount.
4. **Hot path de áudio: custo por amostra importa.** `audio/pipeline.rs` e
   `audio/transcription/worker.rs` rodam por janela de áudio. Alocação por iteração, `format!` em
   log de nível `info`, ou clone desnecessário de `Vec<f32>` são problemas reais ali — e não são
   problemas em `summary/` ou em componentes React.
5. **Log de hot path usa `perf_debug!` / `perf_trace!`.** As macros de `lib.rs` expandem para nada
   em release; `log::debug!` direto não.
6. **Concorrência: leia os locks.** `std::sync::Mutex` (usado em `RecordingState`) não pode ser
   mantido através de um `.await`; `tokio::sync::RwLock`/`Mutex` pode. Misturar os dois é o defeito
   de concorrência mais provável neste código.
7. **Persistência: migration + repositório + modelo.** Coluna nova exige arquivo em
   `frontend/src-tauri/migrations/` com nome `<YYYYMMDDHHMMSS>_<descricao>.sql`, atualização no
   repositório correspondente em `database/repositories/` e no modelo em `database/models.rs`.
8. **Priorize antes de escrever.** Ordem: corretude → perda de dado do usuário (áudio/transcrição)
   → concorrência → contrato IPC quebrado → performance de hot path → legibilidade. Diga o que é
   bloqueante e o que é sugestão.

## Examples

**Ciclo de vida de listener — o padrão correto já existe no repo**

`frontend/src/hooks/useImportAudio.ts` resolve três problemas de uma vez: callbacks em `ref` (para
não re-registrar listener a cada render), guarda de unmount entre o `await listen` e o `push`, e
cleanup de todos os unlisteners.

```typescript
// frontend/src/hooks/useImportAudio.ts
useEffect(() => {
  const unlisteners: UnlistenFn[] = [];
  const cleanedUpRef = { current: false };

  const setupListeners = async () => {
    const unlistenProgress = await listen<ImportProgress>('import-progress', (event) => {
      if (isCancelledRef.current) return;
      setProgress(event.payload);
      setStatus('processing');
    });
    if (cleanedUpRef.current) { unlistenProgress(); return; }  // desmontou durante o await
    unlisteners.push(unlistenProgress);
    // ... 'import-complete' e 'import-error' com a mesma guarda
  };

  setupListeners();
  return () => {
    cleanedUpRef.current = true;
    unlisteners.forEach((unlisten) => unlisten());
  };
}, []);
```

Comentário útil quando o diff não faz isso:

> Bloqueante: o `listen('import-progress')` não guarda o unlisten. Se o componente desmontar durante
> a gravação, o callback continua atualizando estado de um componente morto e, ao remontar, passam a
> existir dois listeners para o mesmo evento (progresso duplicado). Siga o padrão de
> `useImportAudio.ts`: `cleanedUpRef` antes do `push` e `unlisteners.forEach` no cleanup.

**Log em hot path**

```rust
// Problema, em audio/pipeline.rs ou audio/transcription/worker.rs:
info!("Mixing window: mic={} sys={}", mic_window.len(), sys_window.len());

// Correção — as macros de lib.rs somem em release:
crate::perf_debug!("Mixing window: mic={} sys={}", mic_window.len(), sys_window.len());
```

> Esse `info!` roda uma vez por janela de mixagem e formata duas strings em cada passagem, também em
> build de release. Use `perf_debug!` (definida em `frontend/src-tauri/src/lib.rs`), que expande
> para nada fora de `debug_assertions`. Se o dado for para diagnóstico agregado,
> `AudioMetricsBatcher` (`audio/batch_processor.rs`) já existe para isso.

**Erro de comando precisa ser acionável**

```rust
// Problema, no limite de um #[tauri::command]:
.map_err(|e| e.to_string())?

// Preferido:
.map_err(|e| format!("Failed to list audio devices: {}", e))?
```

> Essa string vira a mensagem que o usuário vê. `AudioError::user_message()` em
> `audio/recording_state.rs` é a referência de tom esperada ("Microphone permission denied"), não
> `Os { code: 2 }`.

**Guard de lock atravessando `.await`**

```rust
// Problema — RecordingState (audio/recording_state.rs) usa std::sync::Mutex:
let device = state.microphone_device.lock().unwrap();
some_async_call(&device).await;   // guard vive através do await point

// Correção: extrair o dado e soltar o lock antes do await:
let device = { state.microphone_device.lock().unwrap().clone() };
some_async_call(&device).await;
```

## Quality Bar

- Feedback separa **bloqueante** de **sugestão** explicitamente; sem isso o autor adivinha.
- Cada apontamento diz *por que* é problema neste código, citando o caminho real do arquivo.
- Travessia verificada: comando registrado em `generate_handler!`, tipo espelhado em
  `frontend/src/types/index.ts`, service atualizado.
- Nenhum `listen` sem `unlisten`; nenhuma corrida entre `await listen` e unmount.
- Nenhum log incondicional em hot path de áudio; `perf_debug!`/`perf_trace!` onde cabe.
- Nenhum guard de `std::sync::Mutex` atravessando `.await`.
- Migration presente quando há coluna nova, com timestamp maior que o da última existente.
- Nomenclatura de áudio mantida: `microphone` / `system`, nunca `input` / `output`.
- Caminhos resolvidos pelas APIs de path do Tauri, nunca literais de diretório.
- Padrão bom que aparecer no diff é reconhecido — o repo tem exemplos fortes (`useImportAudio.ts`,
  os testes de `audio/vad.rs`) e vale citá-los como referência para o resto do time.

## Resource Strategy

- `scripts/` só se um check virar mecânico e repetitivo — o candidato mais forte é comparar os
  `#[tauri::command]` declarados com o conteúdo de `generate_handler!`. Enquanto for revisão humana,
  não crie.
- `references/` só se a lista de armadilhas por módulo crescer além do que cabe aqui; hoje o
  contexto de arquitetura vive em `.context/docs/architecture.md` e `.context/docs/data-flow.md`.
- `assets/` não se aplica: esta skill produz feedback, não artefato entregável.
- `pnpm run lint` (em `frontend/`) cobre o lado JS/TS e `cargo check` o lado Rust; não gaste
  comentário de revisão com o que essas ferramentas já pegam.
