---
type: doc
name: product-layer
description: Camada de produto — visão de produto, personas, tom de voz, design system e políticas
category: product
generated: 2026-07-22
status: unfilled
scaffoldVersion: "2.0.0"
---

# Camada de Produto

Curador: agente `devflow:product-context`.

Esta camada guarda o **o quê** e o **para quem** — visão de produto, personas/JTBD, proposta de
valor, princípios de UX e o design system.

## Status: não preenchido

Deliberadamente vazio. Personas, tom de voz e princípios de design são decisões de produto que
precisam de input humano; deduzi-las da árvore de componentes produziria descrição de
implementação disfarçada de intenção de produto.

## Como preencher

```
/devflow:knowledge
/devflow:design init      # semeia design-system e tokens a partir da UI real
```

Documentos típicos desta camada:

| Documento | O que responde |
|---|---|
| `vision.md` | O north-star do produto |
| `persona.md` | Quem usa e qual job-to-be-done |
| `tone-of-voice.md` | Como o produto fala com o usuário |
| `design-system.md` | Tokens, componentes, princípios visuais |
| `policies.md` | Políticas de UX (privacidade, consentimento, defaults) |

## Sinais já presentes no código

Ao preencher, ancore nestes fatos reais em vez de começar do zero:

- **Privacidade como posicionamento**: todo o processamento é local (Whisper/Parakeet embarcados,
  SQLite local, Ollama como opção de LLM local). Isso já é uma tese de produto.
- **Design system de facto**: Radix UI + Tailwind em `frontend/src/components/ui/`, com
  `button.tsx` como componente mais reutilizado do projeto (7 importadores).
- **Fluxo de onboarding existente**: `frontend/src/components/onboarding/` e
  `frontend/src/contexts/OnboardingContext.tsx` já codificam uma jornada de primeiro uso
  (download de modelo, permissões, escolha de provedor).
- **Editor de notas**: BlockNote 0.36 em `frontend/src/components/BlockNoteEditor/`.
