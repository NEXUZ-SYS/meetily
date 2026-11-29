---
type: skill
name: Commit Message
description: Generate commit messages that follow conventional commits and repository scope conventions. Use when Creating git commits after code changes, Writing commit messages for staged changes, or Following conventional commit format for the project
skillSlug: commit-message
phases: [E, C]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---
## Workflow

O repositório é um **fork**: `origin` é `NEXUZ-SYS/meetily` e `upstream` é
`Zackriya-Solutions/meetily`. Commits daqui podem acabar em um PR para o upstream, então a mensagem
precisa fazer sentido para quem não acompanhou a sessão. `main` é protegida
(`.context/.devflow.yaml`, `protectedBranches: [main]`) — nunca se commita direto nela.

1. **Confira o que está staged**, não o que você lembra de ter mexido:
   `git diff --cached --stat` e depois `git diff --cached`. Arquivo pré-modificado que entrou por
   engano contamina o escopo do commit.
2. **Escolha o tipo** entre os que o histórico realmente usa: `fix`, `feat`, `chore`, `refactor`,
   `docs`, `ci`. `fix` domina de longe; `perf` e `test` ainda não aparecem — se usar, use com
   propriedade.
3. **Escolha o escopo pelo módulo tocado**, não pela camada genérica. Escopos reais em uso:
   `summary`, `onboarding`, `ui`, `frontend`, `tauri`, `macos`, `whisper`, `build`, `tray`, `ai`,
   `readme`, `llama-helper`. Para áudio, prefira o módulo (`audio`, `vad`, `pipeline`). Escopo é
   opcional: `chore: ignore .history/ directory` é uma mensagem válida do repo.
4. **Escreva o assunto no imperativo, em inglês**, sem ponto final e curto. O histórico é todo em
   inglês — mantenha, mesmo que a discussão e a documentação de contexto sejam em pt-BR.
5. **Adicione `[skip ci]` quando o commit não deve disparar build.** É a convenção majoritária deste
   repositório em commits de desenvolvimento; os workflows de build são caros e multiplataforma.
   Omita quando você quer que aquele commit seja construído.
6. **Use o corpo para o "por quê" e para o efeito colateral não óbvio.** O padrão do repo é um
   parágrafo curto ou uma lista de bullets — os dois formatos aparecem no histórico.
7. **Um commit, uma mudança lógica.** Migration + repositório + comando + UI da mesma feature podem
   ir juntos (é a travessia mínima do projeto); refatoração alheia, não.
8. **Não bumpe versão em commit de trabalho.** O `.devflow.yaml` declara `versioning: none`: não há
   bump automático nem esperado na finalização. Quando o bump acontece, é ato deliberado e separado
   — o formato usado é `chore: version bump to v0.4.0`.

## Examples

**Correção com corpo explicando a decisão (formato real de `fix(macos)`)**

```
fix(macos): restore main window on Dock reopen [skip ci]

Handle Tauri's macOS RunEvent::Reopen by reusing the existing
tray::focus_main_window helper, so clicking the Dock icon brings back
the hidden main window after Cmd+W or the red close button.

The exit cleanup path is preserved by switching the run-loop handler
from an Exit-only if-let to a match.
```

**Correção com bullets quando há várias decisões (formato real de `fix(summary)`)**

```
fix(summary): normalize English output for non-English transcripts [skip ci]

- Add a soft English normalization pass when the selected summary language
  is English and the transcript is non-English
- Preserve the direct pass-1 path for detected English transcripts
- Keep non-English targets on the existing translate-from-English flow
```

**Feature que atravessa migration + persistência + UI**

```
feat(summary): persist OpenRouter API key

Add openRouterApiKey to the settings table and wire it through
SettingsRepository::get_api_key and the Settings model, so the provider
selector can persist an OpenRouter key alongside the existing providers.

Migration: frontend/src-tauri/migrations/20250920155811_add_openrouter_api_key.sql
```

Escreva o corpo sobre o que o commit **realmente** faz. Um commit que só adiciona a coluna é
`feat(db): add <provider>ApiKey column`, não "add <provider> provider" — o repositório tem a coluna
`settings.geminiApiKey` sem nenhum consumidor em Rust, e uma mensagem que prometesse o provedor
inteiro teria enganado quem lesse o histórico depois.

**Manutenção sem escopo**

```
chore: ignore .history/ directory
```

O nome da migration segue o mesmo rigor da mensagem: `<YYYYMMDDHHMMSS>_<descricao_snake_case>.sql`,
com timestamp estritamente maior que o do último arquivo em `frontend/src-tauri/migrations/`. Um
timestamp menor que o de uma migration já aplicada simplesmente não roda em bases existentes.

## Quality Bar

- Assunto em inglês, imperativo, sem ponto final, curto o bastante para caber no
  `git log --oneline`.
- Tipo e escopo consistentes com o histórico; o escopo aponta um módulo real do repositório.
- `[skip ci]` presente em commits de desenvolvimento que não precisam de build e ausente quando o
  build é desejado — decisão consciente, não hábito automático.
- Corpo responde "por quê" e registra o efeito colateral que o diff não mostra.
- A mensagem não promete mais do que o diff entrega — commit que só cria coluna diz que cria coluna.
- `git diff --cached` conferido: nada fora do escopo da branch entrou no commit.
- Nenhum bump de versão embutido em commit de feature ou fix (`versioning: none`).
- Nenhum commit direto em `main`; branch nomeada segundo a convenção (`fix/*`, `enhance/*`,
  `chore/*`).
- Nenhuma chave de API, caminho pessoal ou log com conteúdo de reunião no diff ou na mensagem.

## Resource Strategy

- `scripts/` não se justifica: não há `commitlint`, hook de `commit-msg` nem validador de mensagem
  no repositório, e a convenção é aplicada por revisão humana.
- `references/` só se a tabela de escopos por módulo crescer além do que cabe no Workflow acima; a
  fonte de verdade prática continua sendo `git log --format='%s'`.
- `assets/` não se aplica: esta skill produz texto de commit, não artefato versionado.
- Antes de inventar escopo novo, rode
  `git log --format='%s' -200 | grep -oE '^[a-z]+\([a-z0-9_-]+\)'` e reaproveite o que já existe.
