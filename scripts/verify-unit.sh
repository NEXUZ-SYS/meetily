#!/usr/bin/env bash
# Sinal de verificação "unit" do DevFlow (contrato verify: em .context/.devflow.yaml).
#
# Executa a suíte de testes Rust do core Tauri — a única suíte com runner real
# neste repositório (~15 módulos com #[cfg(test)] em audio/, whisper_engine/,
# summary/ e onboarding.rs).
#
# O executor do DevFlow roda este script com cwd na raiz do repositório, por isso
# o cd explícito. Sai com o código de saída do cargo, que é o sinal observado.
set -euo pipefail

cd "$(dirname "$0")/../frontend/src-tauri"
exec cargo test "$@"
