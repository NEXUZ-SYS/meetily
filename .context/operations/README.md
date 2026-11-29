---
type: doc
name: operations-layer
description: Camada de operações — ambientes, entrega, monitoramento, rollback e resposta a incidentes
category: operations
generated: 2026-07-22
status: unfilled
scaffoldVersion: "2.0.0"
---

# Camada de Operações

Curador: agente `devflow:operations-context`.

Esta camada guarda **como o sistema é operado** — ambientes, pipeline de entrega, monitoramento,
rollback, resposta a incidentes e rotação de segredos.

## Status: não preenchido

Deliberadamente vazio, mas com uma ressalva importante: este é um **aplicativo desktop
distribuído**, não um serviço hospedado. Boa parte do vocabulário operacional padrão (ambientes,
SLOs, on-call, rollback de deploy) **não se aplica diretamente**. Preencher com um runbook de
serviço web seria contexto errado.

## O que "operações" significa neste projeto

| Conceito padrão | Equivalente real aqui |
|---|---|
| Deploy | Build e publicação de artefatos por plataforma via GitHub Actions |
| Ambientes | Matriz de plataformas (macOS, Windows, Linux) × backends de aceleração (Metal/CoreML, CUDA, Vulkan, hipBLAS, OpenBLAS, CPU) |
| Rollback | Distribuir uma release anterior; o app tem checagem de update própria (`useUpdateCheck`, `updateService`) |
| Monitoramento | Analytics opt-in via PostHog (`frontend/src-tauri/src/analytics/`, `frontend/src/lib/analytics.ts`, `AnalyticsConsentSwitch.tsx`) |
| Rotação de segredos | Chaves de API de LLM são **do usuário**, guardadas no SQLite local — não há segredo de servidor a rotacionar |

## Superfície de entrega já existente

- `.github/workflows/` — `build.yml`, `build-linux.yml`, `build-macos.yml`, `build-windows.yml`,
  `build-devtest.yml`, `build-test.yml`, `pr-main-check.yml`, `release.yml`
- `scripts/generate-update-manifest-github.js` — gera o manifesto de update
- `scripts/test-update-locally.js` — testa o fluxo de update localmente
- `frontend/package-app.sh`, `frontend/build-gpu.sh`, `frontend/build-gpu.bat`

## Como preencher

```
/devflow:knowledge
```

O item de maior retorno é um runbook de **release**: como cortar uma versão, quais matrizes de
build precisam passar, como o manifesto de update é publicado e como reverter uma release ruim.
