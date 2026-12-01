# FixCraft DevOps Quick Reference

Run these from **Windows PowerShell** in `D:\src`. Start Docker Desktop first and confirm `docker info --format '{{.ServerVersion}}'` works. Use `curl.exe` in PowerShell. The WSL `docker` command maps to Podman here, whose socket is not running.

## 1. Git propre

**Purpose:** Keep a readable history and check which files are changed.

```powershell
git status --short
git log --oneline -5
```

## 2. Check script

**Purpose:** Catch test or build failures before release. `scripts/check.sh` wraps these checks for Bash with Node installed; in this Windows setup, these PowerShell commands were verified:

```powershell
npm test
if ($LASTEXITCODE -ne 0) { throw 'Tests failed' }
npm run build
if ($LASTEXITCODE -ne 0) { throw 'Build failed' }
```

## 3. Conteneuriser

**Purpose:** Build a tagged image and run the app as the non-root `node` user.

```powershell
docker build -t fixcraft:test .
docker run --rm fixcraft:test whoami
docker inspect fixcraft:test --format '{{json .Config.Healthcheck}}'
```

`whoami` should print `node`.

## 4. Assembler avec Compose

**Purpose:** Start the app and database together; Compose waits for the database health check. Only the app port is published.

```powershell
if (!(Test-Path .env)) { Copy-Item .env.example .env }
docker compose up -d --build --wait
docker compose ps
curl.exe --fail --silent --show-error http://localhost:3001/health
```

The health response should show `status: ok`. FixCraft business data uses SQLite; PostgreSQL connectivity is also checked by `/health`.

## 5. Pipeline CI

**Purpose:** Run tests on Node 22 and 24 for pull requests; save JUnit reports and build the image only after tests pass.

```powershell
.\scripts\demo-ci.ps1 -Mode Green
```

Open the PR link it prints and check both Node jobs and the test-report artifacts. `-Mode Red` intentionally fails for the red demo; never tag or merge that branch. The helper requires a clean working tree, so commit or stash local changes first.

## 6. Livrer et mettre en service

**Purpose:** Tag a passing release; CI publishes that exact image and deploys it to its test environment without rebuilding.

```powershell
git switch main
git pull --ff-only origin main
$tag = 'v1.0.3' # use a new, unused version tag for each release
git tag -a $tag -m "Release $tag"
git push origin $tag
```

Only tag a clean `main` commit after the checks pass. `v1.0.2` is the successful release already demonstrated.

## 7. Rollback

**Purpose:** Pull a previously published image and restore it without rebuilding. These commands were verified locally with Docker Desktop:

```powershell
$env:IMAGE_TAG = 'v1.0.2'
docker compose pull --quiet app
docker compose up -d --no-build --wait --quiet-pull
curl.exe --fail --silent --show-error http://localhost:3001/health

$env:IMAGE_TAG = 'v1.0.0'
docker compose pull --quiet app
docker compose up -d --no-build --wait --quiet-pull
curl.exe --fail --silent --show-error http://localhost:3001/health
```

Confirm the first response says `version: v1.0.2` and the second says `version: v1.0.0`.

## Bonus points (+4 maximum)

### 8. Protect `main` (+1)

**Purpose:** Stop a pull request with failing checks from being merged.

This is configured in GitHub, not in the repository files. Open the [branch settings](https://github.com/ErenYea9er69/fixcraft/settings/branches), add a rule for `main`, require a pull request, and require these checks:

- `Test & Build (Node 22)`
- `Test & Build (Node 24)`

**Proof:** On a red demo PR, GitHub should disable the Merge button while checks are failing.

### 9. Deploy automatically from a tag (+2)

**Purpose:** Run tests, publish the image, deploy it to the test environment, and check `/health` when a release tag is pushed.

Use the release command in Step 6 with a new, unused version tag. In the run, confirm **Deploy & Healthcheck** succeeds. The successful [`v1.0.2` run](https://github.com/ErenYea9er69/fixcraft/actions/runs/46517063385) is already a proof.

### 10. Test a Node version matrix (+1)

**Purpose:** Check the same code on Node.js 22 and 24 and see each result separately.

```powershell
Select-String -Path .github/workflows/ci.yml -Pattern "node-version: \['22', '24'\]"
```

**Proof:** In the GitHub Actions run, show both Node test jobs passing and their separate JUnit artifacts.
