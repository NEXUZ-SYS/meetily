---
type: agent
name: Devops Specialist
description: Design and maintain CI/CD pipelines
agentType: devops-specialist
phases: [E, C]
generated: 2026-07-22
status: filled
scaffoldVersion: "2.0.0"
---

## Mission

Manter a cadeia de build, assinatura, empacotamento e distribuição do Meetily: um app desktop Tauri compilado para **macOS (Apple Silicon), Windows (MSI/NSIS) e Linux (deb/AppImage/RPM)**, com aceleração de GPU variando por plataforma, dois sidecars nativos (`llama-helper` e `ffmpeg`) e atualização OTA assinada via manifest `latest.json`. O produto não tem servidor para operar — o "deploy" aqui é **produzir binários assinados e um manifest de update válido**.

## Responsibilities

- Manter os workflows de `.github/workflows/` e o workflow reutilizável `build.yml`.
- Manter a matriz de features de aceleração coerente entre `frontend/src-tauri/Cargo.toml`, `frontend/package.json`, `frontend/scripts/auto-detect-gpu.js` e o passo "Determine build features" da CI.
- Cuidar da compilação e do posicionamento dos sidecars em `frontend/src-tauri/binaries/` (diretório gerado no build, ausente em checkout limpo).
- Cuidar da assinatura: certificado Apple + notarização, DigiCert KeyLocker no Windows, chave de updater do Tauri.
- Manter o fluxo de release: draft de release, build por plataforma, `latest.json` e verificação.
- Manter o sinal de verificação local do DevFlow (`scripts/verify-unit.sh`) funcionando.

## Best Practices

- **A versão canônica é `frontend/src-tauri/tauri.conf.json`.** Todos os workflows extraem a versão de lá com `grep -o '"version": "[^"]*"'`. `frontend/package.json` e `frontend/src-tauri/Cargo.toml` também carregam `0.4.0` e precisam ser mantidos em sincronia manualmente.
- **`versioning: none` no DevFlow.** `.context/.devflow.yaml` declara que **não há bump local**; a versão sobe no `tauri.conf.json` como parte de um commit deliberado (ver histórico: `chore: version bump to v0.4.0`).
- **Nenhum workflow dispara sozinho.** Todos usam `workflow_dispatch`, como o próprio `.github/workflows/WORKFLOWS_OVERVIEW.md` afirma. Não presuma que um PR foi compilado; se quiser validação antes do merge, é preciso acionar `Build and Test - DevTest` manualmente.
- **Features de GPU são decididas na CI, não herdadas do dev.** O passo "Determine build features" de `build.yml` força `--features vulkan` no Windows, `--features openblas` no Linux e nada no macOS (Metal + CoreML já vêm das dependências por `target_os`). Alterar o padrão local em `auto-detect-gpu.js` **não** muda o release.
- **`llama-helper` tem matriz de features própria.** Na CI ele é compilado com `--features metal` no macOS e **CPU-only no Windows e Linux** — no Windows por causa de race condition de CMake em `llama-cpp-sys-2`. Não "conserte" isso sem reproduzir o problema.
- **O nome do binário do sidecar segue o triple do target.** Ex.: `frontend/src-tauri/binaries/llama-helper-x86_64-pc-windows-msvc.exe`. O Tauri resolve `externalBin` por sufixo de target; errar o nome quebra o bundle silenciosamente.
- **Segredo nunca vai para o repositório.** `frontend/.env.example` documenta apenas os nomes (`TAURI_SIGNING_PRIVATE_KEY`, `TAURI_SIGNING_PRIVATE_KEY_PASSWORD`) e recomenda usar secrets do repositório em CI.
- **Trocar a chave do updater invalida o canal de update.** `plugins.updater.pubkey` em `tauri.conf.json` precisa corresponder à `TAURI_SIGNING_PRIVATE_KEY` usada no build; divergência faz o app rejeitar a atualização.
- **Teste o update antes de publicar.** `scripts/generate-update-manifest-github.js` gera o `latest.json` e `scripts/test-update-locally.js` sobe um servidor em `localhost:8080` para validar o fluxo sem publicar.

## Key Project Resources

- `.github/workflows/WORKFLOWS_OVERVIEW.md` — descrição de cada workflow e quando usá-lo.
- `.github/workflows/README_DEVTEST.md` — como acionar o build de desenvolvimento (assinatura desligada por padrão).
- `.github/workflows/ACCELERATION_GUIDE.md` — matriz de aceleração por plataforma na CI.
- `docs/BUILDING.md` e `docs/building_in_linux.md` — build a partir do fonte e dependências de sistema.
- `docs/GPU_ACCELERATION.md` — backends suportados e comportamento de fallback.
- `.context/.devflow.yaml` — `verify.unit`, `git.strategy: branch-flow`, `prCli: gh`, `protectedBranches: [main]`, `versioning: none`.
- `CONTRIBUTING.md` — fluxo de branches e PR do upstream.

## Repository Starting Points

| Caminho | Papel |
| --- | --- |
| `.github/workflows/build.yml` | Workflow reutilizável (`workflow_call`) que faz o build de verdade em todas as plataformas. |
| `.github/workflows/build-test.yml` | Matriz de teste chamando `build.yml` para macOS ARM, Ubuntu 22.04 (deb), Ubuntu 24.04 (AppImage/RPM) e Windows. |
| `.github/workflows/build-devtest.yml` | Build rápido de desenvolvimento, assinatura opcional, retenção de artefato de 14 dias. |
| `.github/workflows/build-{linux,macos,windows}.yml` | Builds standalone por plataforma, com inputs de tipo de build e bundle. |
| `.github/workflows/release.yml` | Três etapas: `create-release` (draft + resolução de tag), `build-all-platforms` (macOS ARM + Windows), `release-summary`. |
| `.github/workflows/pr-main-check.yml` | Workflow "Validation Check": lê a versão, checa a branch e valida o formato semver. Trigger manual. |
| `frontend/src-tauri/tauri.conf.json` | Versão, `bundle.targets`, `externalBin`, `resources`, assinatura macOS/Windows, config do updater. |
| `frontend/src-tauri/Cargo.toml` | Features de aceleração e dependências por `target_os`. |
| `Cargo.toml` (raiz) | Workspace: `frontend/src-tauri` + `llama-helper`. |
| `frontend/scripts/tauri-auto.js` e `frontend/scripts/auto-detect-gpu.js` | Seleção automática de feature de GPU no desenvolvimento local. |
| `scripts/` | `verify-unit.sh`, `generate-update-manifest-github.js`, `test-update-locally.js`. |
| `frontend/build-gpu.{sh,bat,ps1}` e `frontend/dev-gpu.{sh,bat,ps1}` | Helpers de build com GPU fora da CI. |

## Key Files

- `.github/workflows/build.yml` — pnpm/Node/Rust setup e cache, dependências de Ubuntu 22.04 e 24.04, Vulkan SDK no Windows, DigiCert KeyLocker, certificado Apple, "Determine build features", build dos sidecars, `tauri-action`, remoção de `libwayland-client.so` do AppImage, upload por plataforma.
- `frontend/src-tauri/tauri.conf.json` — `bundle.targets` (`deb`, `appimage`, `msi`, `nsis`, `app`, `dmg`), `createUpdaterArtifacts: true`, `externalBin: ["binaries/llama-helper", "binaries/ffmpeg"]`, `resources: ["templates/*.json"]`, `macOS.entitlements`, `windows.signCommand`.
- `frontend/src-tauri/entitlements.plist` — referenciado pelo bundle macOS com `hardenedRuntime: true`.
- `frontend/src-tauri/Cargo.toml` — `default = ["platform-default"]`; features manuais `metal`, `coreml`, `cuda`, `vulkan`, `hipblas`, `openblas`, `openmp`.
- `llama-helper/Cargo.toml` — features `metal`/`cuda`/`vulkan` próprias e perfil de release otimizado por tamanho (`opt-level = "s"`, `lto = true`).
- `frontend/package.json` — scripts `tauri:dev:*` e `tauri:build:*` por variante de aceleração; **não existe script `test`**.
- `scripts/verify-unit.sh` — `cd frontend/src-tauri && cargo test`.
- `scripts/generate-update-manifest-github.js` — gera `latest.json` a partir de `frontend/src-tauri/target/release/bundle/updater`.
- `scripts/test-update-locally.js` — serve `latest.json` em `http://localhost:8080` para testar OTA.
- `frontend/.env.example` — nomes das variáveis de assinatura do Tauri.
- `frontend/clean_build.sh`, `frontend/clean_build_windows.bat`, `frontend/package-app.sh` — builds de produção locais.

## Architecture Context

**Pipeline de build (via `build.yml`).** Checkout → extrai versão do `tauri.conf.json` → decide perfil (debug/release) → setup de pnpm 8 e Node 20 com cache → Rust stable com `Swatinem/rust-cache` → dependências de sistema por versão de Ubuntu → Vulkan SDK no Windows → assinatura (DigiCert no Windows, certificado Apple no macOS) → instala dependências do frontend → `rustup target add` → determina features → **compila `llama-helper` e copia para `frontend/src-tauri/binaries/`** → cache do binário do FFmpeg → build com `tauri-action` → pós-processamento do AppImage no Linux → upload dos artefatos.

**Matriz de aceleração efetiva na CI.**

| Plataforma | App (whisper-rs) | Sidecar `llama-helper` |
| --- | --- | --- |
| macOS (aarch64) | Metal + CoreML (via dependências de `target_os`) | `--features metal` |
| Windows (x86_64-msvc) | `--features vulkan` | CPU-only (race condition de CMake em `llama-cpp-sys-2`) |
| Linux (x86_64-gnu) | `--features openblas` | CPU-only |

**Release.** `release.yml` cria primeiro um draft de release, resolvendo a tag a partir da versão do `tauri.conf.json` e incrementando um sufixo quando `vX.Y.Z` já existe. Depois chama `build.yml` para **macOS ARM e Windows** (Linux não entra na matriz de release atual), com `sign-binaries: true` e upload direto pelo `tauri-action`. Por fim, `release-summary` lista os assets e mostra o conteúdo do `latest.json`.

**Canal de update.** O endpoint configurado é `https://github.com/Zackriya-Solutions/meeting-minutes/releases/latest/download/latest.json` — aponta para o **upstream**, não para o fork `NEXUZ-SYS`. Qualquer build distribuído a partir do fork precisa dessa decisão explícita: ou muda o endpoint, ou aceita receber updates do upstream.

**Segredos usados pela CI** (nomes, não valores): `APPLE_CERTIFICATE`, `APPLE_CERTIFICATE_PASSWORD`, `KEYCHAIN_PASSWORD`, `APPLE_ID`, `APPLE_ID_PASSWORD`, `APPLE_PASSWORD`, `APPLE_TEAM_ID`, `SM_HOST`, `SM_API_KEY`, `SM_CLIENT_CERT_FILE_B64`, `SM_CLIENT_CERT_PASSWORD`, `SM_CODE_SIGNING_CERT_SHA1_HASH`, `TAURI_SIGNING_PRIVATE_KEY`, `TAURI_SIGNING_PRIVATE_KEY_PASSWORD`, `MEETILY_RSA_PUBLIC_KEY`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `GITHUB_TOKEN`.

**Verificação local é o único gate automático.** Como nada roda em `push`/`pull_request`, o contrato prático do repositório é: `bash scripts/verify-unit.sh` (Rust) e `cd frontend && pnpm run lint` (TS). Não existe runner de teste JS — os três arquivos em `frontend/tests/lib/` não são executados por nenhum script.

## Key Symbols for This Agent

| Item | Onde | Significado operacional |
| --- | --- | --- |
| `workflow_call` inputs de `build.yml` | `.github/workflows/build.yml` | `platform`, `target`, `build-args`, `release-id`, `asset-prefix`, `asset-name-pattern`, `upload-artifacts`, `sign-binaries`, `repository`, `ref`, `is-debug-build`. |
| Step "Determine build features" | `.github/workflows/build.yml` | Fonte de verdade das features de GPU no release. |
| Step "Build llama-helper sidecar" | `.github/workflows/build.yml` | Compila o sidecar e nomeia por target triple. |
| Job `create-release` | `.github/workflows/release.yml` | Resolve a tag e cria o draft; falha se passar de 100 sufixos para a mesma versão base. |
| Job `build-all-platforms` | `.github/workflows/release.yml` | Matriz de release: `macos-latest`/`aarch64-apple-darwin` e `windows-latest`/`x86_64-pc-windows-msvc`. |
| `bundle.createUpdaterArtifacts` | `frontend/src-tauri/tauri.conf.json` | Habilita a geração dos artefatos consumidos pelo `latest.json`. |
| `plugins.updater.pubkey` / `endpoints` | `frontend/src-tauri/tauri.conf.json` | Par com `TAURI_SIGNING_PRIVATE_KEY`; endpoint aponta para releases do upstream. |
| `externalBin` | `frontend/src-tauri/tauri.conf.json` | `binaries/llama-helper` e `binaries/ffmpeg`. |
| `[features]` | `frontend/src-tauri/Cargo.toml` | `platform-default` (padrão) + as seis features manuais de aceleração. |
| `detectGPU()` | `frontend/scripts/auto-detect-gpu.js` | Detecção local; alimenta `tauri-auto.js`, que aceita override por `TAURI_GPU_FEATURE`. |
| `generate-update-manifest-github.js` | `scripts/` | Assinatura de manifest e URLs de GitHub Release; aceita `<version> [bundle-dir] [output-file] [notes]`. |
| `verify-unit.sh` | `scripts/` | Gate declarado em `.context/.devflow.yaml`. |

## Documentation Touchpoints

- `.github/workflows/WORKFLOWS_OVERVIEW.md` — atualizar sempre que um workflow nascer, mudar de trigger ou de matriz.
- `.github/workflows/README_DEVTEST.md` e `.github/workflows/ACCELERATION_GUIDE.md` — manter alinhados com o passo real de features.
- `docs/BUILDING.md` e `docs/building_in_linux.md` — dependências de sistema e passos de build local.
- `README.md` (raiz) — instruções de instalação, plataformas suportadas e formatos de artefato.
- `frontend/.env.example` — nomes de variáveis de assinatura.
- `CLAUDE.md` — seção de comandos de build e notas por plataforma.

## Collaboration Checklist

- [ ] Versão consistente entre `frontend/src-tauri/tauri.conf.json`, `frontend/package.json` e `frontend/src-tauri/Cargo.toml`.
- [ ] Nenhum bump automático inserido — `.context/.devflow.yaml` declara `versioning: none` e `autoFinish.bump: false`.
- [ ] Feature nova de Cargo refletida em: `Cargo.toml`, scripts `tauri:dev:*`/`tauri:build:*` de `frontend/package.json`, `frontend/scripts/auto-detect-gpu.js` e o passo "Determine build features" de `build.yml`.
- [ ] Sidecar novo ou renomeado: adicionado a `externalBin`, compilado no `build.yml` e nomeado com o target triple correto em `frontend/src-tauri/binaries/`.
- [ ] Dependência nativa nova refletida nos passos de instalação de Ubuntu 22.04 **e** 24.04, e documentada em `docs/building_in_linux.md`.
- [ ] Alterou assinatura ou updater: `pubkey` do `tauri.conf.json` casa com a chave privada em uso; fluxo testado com `node scripts/generate-update-manifest-github.js` + `node scripts/test-update-locally.js`.
- [ ] Endpoint do updater conferido — hoje aponta para `Zackriya-Solutions/meeting-minutes`, não para o fork.
- [ ] Nenhum segredo em texto claro em workflow, script ou commit.
- [ ] `bash scripts/verify-unit.sh` verde antes de acionar qualquer build.
- [ ] Build de validação acionado manualmente (`Build and Test - DevTest`) quando a mudança toca toolchain, features ou bundle — a CI não dispara sozinha.
- [ ] Branch e PR conforme `branch-flow`: `main` protegida, PR via `gh`, PRs do fork direcionados ao upstream quando for o caso.

## Hand-off Notes

- **Para `backend-specialist`**: informe quais features estarão ativas em cada plataforma no release, para que os caminhos de fallback (`WhisperCompiledBackend`, `whisper_context_acceleration_for`) reflitam a realidade do artefato distribuído.
- **Para `architect-specialist`**: reporte o custo real de cada combinação nova de feature/target/sidecar (tempo de build, tamanho de bundle, risco de assinatura) antes que a decisão seja tomada.
- **Para `code-reviewer`**: sinalize que `Cargo.toml`, `tauri.conf.json` e `.github/workflows/` não passam por validação automática antes do merge — mudanças ali exigem execução manual de workflow como evidência.
- **Para `documentation-writer`**: entregue o delta de `.github/workflows/WORKFLOWS_OVERVIEW.md` e de `docs/BUILDING.md` sempre que a matriz ou os passos mudarem.
- **Para `security-auditor`**: escale mudança em segredos, no `pubkey` do updater, no endpoint de update ou no comando de assinatura do Windows.
- **Recebe de**: `prevc-confirmation` (finalização de branch e release), `architect-specialist` (nova dependência estrutural).
