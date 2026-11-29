---
type: skill
name: Bug Investigation
description: Investigate bugs systematically and perform root cause analysis. Use when Investigating reported bugs, Diagnosing unexpected behavior, or Finding the root cause of issues
skillSlug: bug-investigation
phases: [E, V]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---
## Workflow

Bugs no Meetily atravessam camadas heterogêneas (React → IPC Tauri → Rust → whisper.cpp → SQLite) e
dependem de hardware e de sistema operacional. A primeira pergunta útil nunca é "onde está o bug",
é **"em qual camada o sintoma nasce"**.

1. **Colete o ambiente antes do sintoma.** SO e versão, dispositivo de microfone e de sistema
   (com/sem BlackHole, Bluetooth?), modelo Whisper/Parakeet carregado, feature de GPU compilada
   (`metal`/`cuda`/`vulkan`/CPU), provedor de LLM. Metade dos bugs de áudio é específica de
   plataforma ou de dispositivo Bluetooth.
2. **Reproduza com log estruturado.** Rode `RUST_LOG=debug ./clean_run.sh` a partir de `frontend/`,
   ou estreite o escopo: `RUST_LOG=app_lib::audio=debug ./clean_run.sh`. O crate é `app_lib`; alvos
   úteis são `app_lib::audio`, `app_lib::summary`, `app_lib::whisper_engine`, `app_lib::database`.
3. **Localize a camada pelo sinal.**
   - Nada acontece ao clicar → o `invoke` falhou; confira se o comando está em `generate_handler!`
     de `frontend/src-tauri/src/lib.rs` e olhe o console do DevTools.
   - UI parada mas Rust trabalhando → o evento não chega; confira o `listen` correspondente em
     `frontend/src/services/`.
   - Áudio distorcido ou picotado → `audio/pipeline.rs` (ring buffer, resampling, mixagem) e
     `audio/stream.rs` (`AudioStream`, `AudioStreamManager` — a captura que
     `audio/recording_manager.rs` de fato usa). Cuidado: `audio/capture/microphone.rs` é um stub
     vazio e o `CLAUDE.md` do repositório aponta para o lugar errado aqui.
   - Transcrição vazia ou fragmentada → `audio/vad.rs` (segmentação) ou
     `audio/transcription/worker.rs` (filtro de confiança).
   - Resumo em idioma errado ou vazio → `summary/processor.rs` e `summary/language_detection.rs`.
   - Dado some após reiniciar → `database/repositories/` e as migrations em
     `frontend/src-tauri/migrations/`. Antes de caçar bug de escrita, confirme que existe
     **consumidor**: parte do schema é órfã. As tabelas `meeting_notes` e `licensing`, a coluna
     `transcripts.speaker` e a coluna `settings.geminiApiKey` foram criadas por migration e não têm
     nenhuma referência no código Rust. "O dado não persiste" nesses casos não é regressão — é
     feature nunca ligada.
4. **Use os avisos que o código já emite.** O pipeline grita antes de degradar: os logs
   `⚠️ Microphone buffer overflow` e `🔴 SYSTEM AUDIO BUFFER OVERFLOW` em `audio/pipeline.rs`
   precedem distorção audível, e o evento `chunk-drop-warning` chega ao frontend via
   `recordingService.onChunkDropWarning`. Procure-os antes de instrumentar de novo.
5. **Delimite no histórico.** `git log --oneline -- frontend/src-tauri/src/audio/pipeline.rs` costuma
   ser mais rápido que `git bisect` aqui, porque cada build completo é caro (o `build.rs` compila
   whisper.cpp e baixa o binário do FFmpeg).
6. **Formule a hipótese como afirmação falseável** e escolha o experimento mais barato que a derruba
   — de preferência um teste `#[cfg(test)]` no módulo suspeito, não uma sessão manual de gravação.
7. **Congele o achado em teste de regressão** antes de corrigir, quando a lógica for pura. Se o bug
   estiver em código que depende de dispositivo, extraia a parte determinística primeiro (foi assim
   que `audio/vad.rs` e `summary/processor.rs` ficaram testáveis).
8. **Verifique com `bash scripts/verify-unit.sh`** (na raiz do repo) — é o único sinal automatizado
   de teste do projeto.

## Examples

**Nota de investigação — áudio do sistema distorcido em macOS**

```
## Bug: áudio do sistema "picota" após ~2 min de gravação (macOS + BlackHole)

### Ambiente
macOS 14, mic = Built-in Microphone, sistema = BlackHole 2ch,
build padrão (platform-default → Metal), modelo whisper base.

### Reprodução
1. Iniciar gravação com mic + BlackHole
2. Tocar áudio contínuo por 2 minutos
3. Reproduzir o arquivo salvo → falhas periódicas

### Coleta
RUST_LOG=app_lib::audio=debug ./clean_run.sh

Log relevante (frontend/src-tauri/src/audio/pipeline.rs):
  🔴 SYSTEM AUDIO BUFFER OVERFLOW: ... dropping ... samples - THIS CAUSES DISTORTION!
  📊 Ring buffer status: mic=... samples, sys=... samples (max=...)

### Hipótese
O produtor de áudio do sistema entrega em rajadas maiores que a janela de mixagem e
AudioMixerRingBuffer::add_samples descarta o excedente (pop_front) antes de extract_window
consumir. O caminho de gravação perde amostras; o de transcrição não, porque é alimentado
separadamente.

### Confirmação
Correlacionar o timestamp do primeiro OVERFLOW com o instante da primeira falha audível
no arquivo salvo por RecordingSaver.

### Superfície de correção
audio/pipeline.rs — dimensionamento de window_size_samples / max_buffer_size, ou
backpressure na captura (audio/stream.rs, AudioStreamManager — é o caminho que
recording_manager.rs realmente usa) em vez de descarte silencioso.
```

**Isolar o comportamento em teste em vez de reproduzir à mão (padrão real do repo)**

Quando o sintoma é "o VAD fragmenta demais a fala", o experimento não precisa de microfone —
`audio/vad.rs` já gera áudio sintético e compara estratégias de segmentação:

```rust
// frontend/src-tauri/src/audio/vad.rs (mod tests)
#[test]
fn test_vad_400ms_vs_2000ms_segmentation() {
    let audio = generate_test_audio_with_speech(60.0, 16000);

    let segments_400 = get_speech_chunks(&audio, 400).expect("400ms processing failed");
    let segments_2000 = get_speech_chunks(&audio, 2000).expect("2000ms processing failed");

    assert!(
        segments_2000.len() <= segments_400.len(),
        "2000ms redemption ({} segments) should not produce more segments than 400ms ({})",
        segments_2000.len(), segments_400.len()
    );
}
```

Rode só o módulo suspeito: `cd frontend/src-tauri && cargo test vad`.

## Quality Bar

- Reprodução registrada com ambiente completo (SO, dispositivos, modelo, feature de GPU) — sem isso
  o relato é irreproduzível por outra pessoa.
- Log capturado com `RUST_LOG` filtrado por módulo, não `debug` global colado inteiro.
- Camada identificada explicitamente antes de qualquer edição de código.
- Hipótese escrita e derrubada por evidência, não por leitura do código "que parece errado".
- Correção acompanhada de teste `#[cfg(test)]` sempre que a lógica for determinística; quando não
  for, o motivo fica registrado no PR.
- Comportamento verificado nas plataformas afetadas — `audio/devices/platform/` tem implementação
  separada por SO, e "funciona no meu Linux" não cobre WASAPI nem ScreenCaptureKit.
- `bash scripts/verify-unit.sh` executado e verde antes de declarar resolvido.
- Nenhuma investigação termina em `backend/`: aquele código não roda no produto.

## Resource Strategy

- `scripts/` só se surgir um procedimento de reprodução repetitivo e determinístico — por exemplo,
  gerar um WAV sintético e alimentá-lo pelo caminho de import. Hoje `scripts/inject_transcript.py`
  é o único utilitário desse tipo no repo; prefira estendê-lo a criar outro.
- `references/` só se o mapa "sintoma → módulo" crescer além do que cabe no Workflow acima.
- `assets/` não se aplica: esta skill produz diagnóstico, não artefato entregável.
- Amostras de áudio de reprodução não entram no repositório; anexe ao issue/PR ou guarde no
  scratchpad da sessão.
