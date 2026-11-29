---
type: doc
name: business-layer
description: Camada de negócio — visão, ICP, métricas e modelo de negócio do Meetily
category: business
generated: 2026-07-22
status: unfilled
scaffoldVersion: "2.0.0"
---

# Camada de Negócio

Curador: agente `devflow:business-context`.

Esta camada guarda o **porquê** do produto — conhecimento que não é derivável do código:
visão de negócio, perfil de cliente ideal (ICP), métricas de sucesso, modelo de negócio e
restrições de compliance.

## Status: não preenchido

Deliberadamente vazio. O Meetily é um fork de um projeto open-source
(`Zackriya-Solutions/meetily`) mantido em `NEXUZ-SYS/meetily`, e a intenção de negócio deste
fork — se é uso interno, base para um produto derivado, ou contribuição upstream — **não está
no código** e não pode ser inferida dele. Preencher isso com suposições produziria contexto
falso, que é pior que contexto ausente.

## Como preencher

```
/devflow:knowledge
```

Documentos típicos desta camada:

| Documento | O que responde |
|---|---|
| `vision.md` | Qual resultado de negócio este fork persegue |
| `icp.md` | Quem é o cliente/usuário ideal |
| `metrics.md` | Como o sucesso é medido |
| `business-model.md` | Como o valor é capturado (se aplicável) |
| `compliance.md` | Restrições regulatórias (relevante: gravação de reuniões, LGPD/GDPR, consentimento) |

Note que o produto já carrega decisões com peso de compliance — captura de áudio de
participantes, armazenamento local de transcrições, chaves de API de provedores LLM em banco
local. Documentar a postura de compliance aqui é o item de maior retorno desta camada.
