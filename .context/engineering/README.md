---
type: doc
name: engineering-layer
description: Camada de engenharia — arquitetura, standards, ADRs, stacks e subsistemas
category: engineering
generated: 2026-07-22
status: unfilled
scaffoldVersion: "2.0.0"
---

# Camada de Engenharia

Curador: agente `devflow:engineering-context`.

Esta camada guarda o **como o sistema se organiza tecnicamente** — narrativa de arquitetura,
Standards lintáveis, ADRs, stacks versionados e documentação de subsistemas.

## Status: não preenchido

Vazio por ora. Diferente das camadas de negócio e produto, esta camada **é** derivável do código
— e boa parte dela já foi capturada em `.context/docs/` (`architecture.md`, `data-flow.md`,
`tooling.md`). Esta camada é para o que vai além: decisões registradas, convenções com
enforcement e referência de stack versionada.

## Estrutura desta camada

| Subdiretório | Conteúdo | Como criar |
|---|---|---|
| `adrs/` | Architecture Decision Records | `/devflow:devflow-adr new` |
| `standards/` | Convenções operacionais com linter | `/devflow standards eject <id>` ou `devflow:standards-builder` |
| `stacks/` | Manifesto de docs versionadas por tecnologia | `/devflow:scrape-stack-batch` |
| (docs narrativos) | Arquitetura, metodologia, visão geral | `/devflow:knowledge` |

> **Standards default:** o DevFlow já disponibiliza ~20 standards de engenharia carregados
> ao vivo do plugin — eles **não** precisam ser copiados para cá. Só faça `eject` de um standard
> quando quiser customizá-lo para este projeto.

## Decisões que valem virar ADR

Ancoragens reais deste repositório que hoje só existem como código, sem decisão registrada:

- **Abandono do backend Python/FastAPI** em favor do core Rust/Tauri. O diretório `backend/`
  está arquivado e não é suportado — a decisão e sua motivação merecem um ADR.
- **Pipeline de áudio de dois caminhos**: mixagem profissional (ducking por RMS) para gravação vs.
  filtragem por VAD para transcrição, em `frontend/src-tauri/src/audio/pipeline.rs`.
- **Estratégia de aceleração por GPU** via features do Cargo (`metal`, `coreml`, `cuda`, `vulkan`,
  `hipblas`, `openblas`) com `platform-default` e fallback para CPU.
- **Multi-provedor de LLM** (Ollama, Anthropic, Groq, OpenRouter, OpenAI, Gemini) com chaves em
  SQLite local, evidenciado pelas migrations que adicionam cada provedor.
- **Coexistência de `audio/` e `audio_v2/`**, e a permanência de `lib_old_complex.rs` — débito
  técnico que merece decisão explícita de migração ou remoção.

## Como preencher

```
/devflow:devflow-adr new
/devflow:knowledge
```
