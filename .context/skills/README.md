# Skills

Expertise sob demanda para agentes de IA. Skills são procedimentos específicos de tarefa que são ativados quando relevantes.

> Projeto: meeting-minutes (Meetily)

## Skills de plugin vs. skills de projeto

Estes dois conjuntos coexistem e **não se duplicam**:

| Origem | Onde vive | Precisa copiar? |
|---|---|---|
| **Skills do plugin DevFlow** | instalação do plugin (escopo `user`) | **Não.** São carregados automaticamente e aparecem com o prefixo `devflow:` (ex.: `devflow:adr-builder`, `devflow:prevc-flow`, `devflow:standards-builder`). Veja a lista completa com `/devflow help`. |
| **Skills deste projeto** | `.context/skills/` (este diretório) | Sim — ficam versionados no repositório e são específicos do Meetily. |

Um diretório `.context/skills/` enxuto **não** significa que faltam skills: dezenas já chegam pelo plugin. Este diretório é para fluxos que só fazem sentido aqui.

## Skills disponíveis neste projeto

| Skill | Descrição | Fases |
|-------|-----------|-------|
| [Api Design](./api-design/SKILL.md) | Desenho da superfície de comandos e eventos Tauri | P, R |
| [Bug Investigation](./bug-investigation/SKILL.md) | Investigação sistemática e análise de causa raiz | E, V |
| [Code Review](./code-review/SKILL.md) | Revisão de qualidade, padrões e boas práticas | R, V |
| [Commit Message](./commit-message/SKILL.md) | Mensagens de commit no padrão do repositório | E, C |
| [Documentation](./documentation/SKILL.md) | Documentação técnica e atualização de contexto | P, C |
| [Feature Breakdown](./feature-breakdown/SKILL.md) | Decomposição de features em tarefas implementáveis | P |
| [Pr Review](./pr-review/SKILL.md) | Revisão de pull requests contra os padrões do projeto | R, V |
| [Refactoring](./refactoring/SKILL.md) | Reestruturação segura, sem mudança de comportamento | E |
| [Security Audit](./security-audit/SKILL.md) | Revisão de segurança e superfície de exposição | R, V |
| [Test Generation](./test-generation/SKILL.md) | Desenho e geração de testes | E, V |

> Os skills de workflow PREVC (`dotcontext-workflow*`, `dotcontext-tooling`) **não** vivem neste diretório — eles vêm do harness/plugin. O scaffold inicial do dotcontext os listava aqui por engano, com links quebrados; a tabela acima reflete apenas o que existe de fato em `.context/skills/`.

## Como criar um skill novo

Use `/devflow skill-creation` para gerar um skill seguindo o padrão DevFlow, ou crie o diretório à mão:

```
.context/skills/
└── meu-skill/
    ├── SKILL.md          # Obrigatório: definição do skill
    ├── scripts/          # Opcional: helpers determinísticos
    ├── references/       # Opcional: detalhes carregados sob demanda
    └── assets/           # Opcional: recursos de saída
```

### Anatomia de um skill

O arquivo em `.context/skills/` guarda metadados de scaffold para o dotcontext rastrear o status de preenchimento. Quando exportado para os diretórios de skill das ferramentas de IA, o frontmatter portável mantém apenas:

```md
---
name: meu-skill
description: O que o skill faz e os gatilhos concretos de quando usá-lo
---

## Workflow
1. Passo um
2. Passo dois

## Examples
[Exemplo curto e real do repositório]

## Quality Bar
- Checagens e restrições que mantêm o skill confiável

## Resource Strategy
- Quando adicionar `scripts/`, `references/` ou `assets/`
```

Mantenha a linguagem de ativação no `description` do frontmatter, o corpo conciso, e evite docs extras (`README.md`, `CHANGELOG.md`) dentro da pasta do skill.

## Mapeamento de fases PREVC

| Fase | Nome | Skills |
|------|------|--------|
| P | Planning | feature-breakdown, documentation, api-design |
| R | Review | pr-review, code-review, api-design, security-audit |
| E | Execution | commit-message, test-generation, refactoring, bug-investigation |
| V | Validation | pr-review, code-review, test-generation, security-audit |
| C | Confirmation | commit-message, documentation |
