---
type: skill
name: Pr Review
description: Review pull requests against team standards and best practices. Use when Reviewing a pull request before merge, Providing feedback on proposed changes, or Validating PR meets project standards
skillSlug: pr-review
phases: [R, V]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---
## Workflow

Contexto que muda tudo neste repositório: é um **fork** (`origin` = `NEXUZ-SYS/meetily`,
`upstream` = `Zackriya-Solutions/meetily`), `main` é **protegida**, PRs são abertos e mesclados via
`gh` (`.context/.devflow.yaml`: `prCli: gh`, `branchProtection: true`), e `versioning: none` — não
há bump de versão embutido no fluxo de merge.

E o mais importante: **nenhum workflow do GitHub Actions roda testes**. Todos os arquivos em
`.github/workflows/` são `workflow_dispatch` (manual) ou `workflow_call`; `pr-main-check.yml`, apesar
do nome, é disparo manual e só valida o formato da versão em `tauri.conf.json`. Não existe check
automático que barre um PR quebrado. **A revisão é o gate.**

1. **Confirme o alvo do PR.** Mudança do fork vai para `origin/main`; contribuição a montante vai
   para `Zackriya-Solutions/meetily`. Alvo errado é o primeiro item a verificar, não o último.
2. **Leia a descrição contra o diff.** `.github/pull_request_template.md` pede issue relacionada,
   tipo de mudança, testes e checklist — mas é checkbox: "All tests pass" marcado não prova nada
   aqui, porque nada roda automaticamente. Se a descrição não diz qual caminho do produto muda
   (gravação, transcrição, resumo, persistência, UI), peça antes de revisar linha a linha.
   Atenção também ao item "Branch is up to date with devtest" do template: confirme com o autor
   qual é a base pretendida, porque o fluxo declarado deste fork usa `main` como base protegida.
3. **Rode a verificação localmente** — não há CI que faça por você:
   `bash scripts/verify-unit.sh` (na raiz, roda `cargo test` no core Rust) e `pnpm run lint`
   (em `frontend/`). Registre no PR que rodou e o resultado.
4. **Verifique a travessia.** Comando novo em `generate_handler!` de `frontend/src-tauri/src/lib.rs`;
   struct de payload espelhada em `frontend/src/types/index.ts`; wrapper em
   `frontend/src/services/`.
5. **Cheque as migrations.** Timestamp maior que o da última existente em
   `frontend/src-tauri/migrations/`; migration nunca é editada depois de mesclada — corrige-se com
   outra migration.
6. **Avalie o alcance de plataforma.** Diff em `audio/devices/platform/` ou em `capture/` afeta
   WASAPI, ScreenCaptureKit e ALSA/PulseAudio de formas diferentes. Pergunte em quais SOs foi
   testado; ninguém tem os três à mão.
7. **Cheque o impacto no build.** Mexer em `Cargo.toml`, nas features de GPU
   (`metal`/`coreml`/`cuda`/`vulkan`/`hipblas`/`openblas`), no `build.rs` ou no `tauri.conf.json`
   afeta os builds multiplataforma que rodam manualmente depois. Isso merece verificação explícita
   antes do merge, não depois.
8. **Feche com veredito explícito.** Aprovado, aprovado-com-sugestões, ou mudanças necessárias — e
   diga o que precisa acontecer para virar aprovação.

## Examples

**Descrição de PR que serve para revisar** (o autor entrega o contexto que o diff não tem)

```markdown
## O que muda
Corrige a perda de amostras de áudio do sistema em sessões longas: a janela do
AudioMixerRingBuffer descartava o excedente silenciosamente quando o produtor
entregava em rajada.

## Caminho afetado
Caminho de gravação (audio/pipeline.rs). O caminho de transcrição não muda —
ele é alimentado em separado.

## Verificação
- bash scripts/verify-unit.sh → OK
- pnpm run lint (frontend/) → OK
- Manual: Linux/PulseAudio, mic Built-in + monitor do sistema, gravação de 10 min,
  nenhum "SYSTEM AUDIO BUFFER OVERFLOW" no log com RUST_LOG=app_lib::audio=debug

## Não testado
macOS (ScreenCaptureKit) e Windows (WASAPI loopback) — preciso de alguém com
essas máquinas antes do merge.

## Migrations
Nenhuma.
```

**Comentário de mudanças necessárias — específico e acionável**

```markdown
Mudanças necessárias antes do merge:

1. **Bloqueante** — `whisper_get_model_stats` está definido mas não aparece em
   `generate_handler!` (frontend/src-tauri/src/lib.rs). O `invoke` do frontend vai
   falhar em runtime; nada no CI pega isso.

2. **Bloqueante** — a migration `20251110000000_add_...` tem timestamp anterior a
   `20251110000001_add_speaker_field.sql`, que já está em main. Renomeie com um
   timestamp posterior ao último arquivo do diretório.

3. **Sugestão** — o `listen('model-download-progress')` do novo hook não guarda o
   unlisten. Siga o padrão de `frontend/src/hooks/useImportAudio.ts` (cleanedUpRef +
   unlisteners.forEach no cleanup).

Rodei `bash scripts/verify-unit.sh` → verde. Aviso que o item 1 não é coberto por
nenhum teste; confirmei manualmente no bloco generate_handler!.
```

**Comandos úteis com `gh` neste fork**

```bash
gh pr list --head "$(git branch --show-current)"   # PR aberto para a branch atual
gh pr diff <n>                                     # diff sem sair do terminal
gh pr checkout <n>                                 # revisar rodando de verdade
gh pr view <n> --json baseRefName,headRepository   # confirmar alvo (origin x upstream)
```

## Quality Bar

- Alvo do PR confirmado (fork ou upstream) antes de qualquer comentário de código.
- `bash scripts/verify-unit.sh` e `pnpm run lint` rodados localmente pelo revisor ou pelo autor,
  com o resultado registrado no PR — não há CI que substitua isso.
- Travessia IPC verificada manualmente: definição, `generate_handler!`, tipo TypeScript, service.
- Migrations com timestamp monotônico e sem edição de arquivo já mesclado.
- Cobertura de plataforma declarada; o que não foi testado é dito, não omitido.
- Mudança em `Cargo.toml`, features de GPU, `build.rs` ou `tauri.conf.json` sinalizada como risco de
  build multiplataforma.
- Feedback separa bloqueante de sugestão, com o caminho real do arquivo em cada item.
- Nenhuma chave de API, caminho pessoal ou dado de reunião no diff.
- `main` nunca recebe push direto; o merge sai por `gh pr merge` respeitando a proteção da branch.
- Nenhum bump de versão dentro do PR de feature (`versioning: none`).
- Veredito explícito no fim, com o que falta para virar aprovação.

## Resource Strategy

- `scripts/` só se a lacuna de CI virar prioridade — o candidato real é um workflow que rode
  `bash scripts/verify-unit.sh` em `pull_request`. Mas isso é mudança de infraestrutura do
  repositório (`.github/workflows/`), não um script desta skill.
- `references/` só se a matriz "diff toca X → verificar Y em quais SOs" crescer além do Workflow.
- `assets/` não se aplica: esta skill produz revisão, não artefato entregável.
- O template de PR já existe em `.github/pull_request_template.md` — se ele precisar refletir a
  realidade deste fork (verificação local em vez de CI, base `main`), edite o arquivo em `.github/`.
  Não crie uma cópia divergente dentro desta pasta de skill.
