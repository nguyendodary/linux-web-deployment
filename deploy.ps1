# =============================================================
# deploy.ps1 — One-command deployment for Windows + Docker
# Usage: .\deploy.ps1 [-SkipSSL] [-SkipLaravel] [-Down]
# =============================================================
param(
    [switch]$SkipSSL,
    [switch]$SkipLaravel,
    [switch]$Down
)

$ErrorActionPreference = "Stop"

# ── Colours ───────────────────────────────────────────────────
function Write-Step  { param($msg) Write-Host "`n▶ $msg" -ForegroundColor Cyan }
function Write-Ok    { param($msg) Write-Host "  ✔ $msg" -ForegroundColor Green }
function Write-Warn  { param($msg) Write-Host "  ⚠ $msg" -ForegroundColor Yellow }
function Write-Fail  { param($msg) Write-Host "  ✖ $msg" -ForegroundColor Red; exit 1 }

function Show-Banner {
    Write-Host ""
    Write-Host "  ╔══════════════════════════════════════════════════╗" -ForegroundColor Blue
    Write-Host "  ║     Laravel Production Deployment (Docker)       ║" -ForegroundColor Blue
    Write-Host "  ║     Windows + Docker Compose                     ║" -ForegroundColor Blue
    Write-Host "  ╚══════════════════════════════════════════════════╝" -ForegroundColor Blue
    Write-Host ""
}

# ── Guards ────────────────────────────────────────────────────
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Write-Fail "Docker not found. Install Docker Desktop first."
}

if (-not (docker info 2>$null)) {
    Write-Fail "Docker daemon is not running. Start Docker Desktop."
}

# ── Load env ──────────────────────────────────────────────────
$envFile = if (Test-Path ".env.deploy.local") { ".env.deploy.local" } else { ".env.deploy" }
Get-Content $envFile | Where-Object { $_ -match "^\s*[^#].*=.*" } | ForEach-Object {
    $parts = $_ -split "=", 2
    [System.Environment]::SetEnvironmentVariable($parts[0].Trim(), $parts[1].Trim(), "Process")
}
$domain  = $env:DOMAIN
$appUrl  = $env:APP_URL
$appDir  = ".\app"

Show-Banner

# ── Teardown ──────────────────────────────────────────────────
if ($Down) {
    Write-Step "Tearing down containers and volumes"
    docker compose --env-file $envFile down -v
    Write-Ok "Done."
    exit 0
}

# ── Step 1: Laravel app ───────────────────────────────────────
Write-Step "Step 1/4 — Checking Laravel app directory"

if (-not (Test-Path "$appDir\artisan")) {
    if ($env:LARAVEL_REPO -ne "") {
        Write-Host "  Cloning from $($env:LARAVEL_REPO)..." -ForegroundColor Gray
        git clone --branch $env:LARAVEL_BRANCH --depth 1 $env:LARAVEL_REPO $appDir
    } else {
        Write-Host "  Creating fresh Laravel project (this takes a minute)..." -ForegroundColor Gray
        $appPath = (Resolve-Path ".\app").Path.Replace("\", "/")
        $env:MSYS_NO_PATHCONV = "1"
        docker run --rm -v "${appPath}:/app" -w /app composer:2 `
            composer create-project --prefer-dist --no-interaction laravel/laravel .
    }
    Write-Ok "Laravel project ready."
} else {
    Write-Ok "Laravel already present — skipping."
}

# ── Step 2: SSL ───────────────────────────────────────────────
Write-Step "Step 2/4 — SSL certificates"

if ($SkipSSL) {
    Write-Warn "SSL generation skipped (--SkipSSL). Ensure ./ssl/ has valid certs."
} elseif (Test-Path ".\ssl\fullchain.pem") {
    Write-Ok "Certificates already exist — skipping."
} else {
    Write-Host "  Generating self-signed certificate for: $domain" -ForegroundColor Gray

    # Use Windows absolute path to avoid Git Bash path conversion mangling the volume mount
    $sslPath = (Resolve-Path ".\ssl").Path.Replace("\", "/")

    $env:MSYS_NO_PATHCONV = "1"
    docker run --rm `
        -v "${sslPath}:/ssl" `
        alpine/openssl req -x509 -nodes -days 365 -newkey rsa:2048 `
            -keyout /ssl/privkey.pem `
            -out    /ssl/fullchain.pem `
            -subj   "/C=US/ST=State/L=City/O=$($env:APP_NAME)/CN=$domain"

    Write-Host "  Generating DH params (~30s)..." -ForegroundColor Gray

    docker run --rm `
        -v "${sslPath}:/ssl" `
        alpine/openssl dhparam -out /ssl/dhparam.pem 2048

    Write-Ok "SSL certificates generated."
}

# ── Step 3: Build & start containers ─────────────────────────
Write-Step "Step 3/4 — Building and starting containers"

docker compose --env-file $envFile build --quiet
docker compose --env-file $envFile up -d

Write-Host "  Waiting for MySQL to be healthy..." -ForegroundColor Gray
$retries = 0
do {
    Start-Sleep -Seconds 3
    $health = docker inspect --format="{{.State.Health.Status}}" laravel_mysql 2>$null
    $retries++
    if ($retries -gt 20) { Write-Fail "MySQL did not become healthy in time." }
} while ($health -ne "healthy")

Write-Ok "All containers running."

# ── Step 4: Bootstrap Laravel ─────────────────────────────────
if (-not $SkipLaravel) {
    Write-Step "Step 4/4 — Bootstrapping Laravel"

    # Check if already initialised
    $keySet = docker compose --env-file $envFile exec php bash -c "grep -c 'APP_KEY=base64:' .env 2>/dev/null || echo 0"
    if ($keySet -gt 0) {
        Write-Ok "Laravel already initialised — running migrations only."
        docker compose --env-file $envFile exec php php artisan migrate --force --no-interaction
    } else {
        # Run the init script inside WSL/Git Bash if available, else inline
        if (Get-Command bash -ErrorAction SilentlyContinue) {
            bash scripts/laravel-init.sh
        } else {
            Write-Warn "bash not found. Run: bash scripts/laravel-init.sh in Git Bash or WSL."
        }
    }
}

# ── Done ──────────────────────────────────────────────────────
Write-Host ""
Write-Host "  ╔══════════════════════════════════════════════════╗" -ForegroundColor Green
Write-Host "  ║           Deployment Successful                  ║" -ForegroundColor Green
Write-Host "  ╚══════════════════════════════════════════════════╝" -ForegroundColor Green
Write-Host ""
Write-Host "  App URL  : $appUrl" -ForegroundColor White
Write-Host "  HTTP     : http://localhost" -ForegroundColor White
Write-Host "  HTTPS    : https://localhost" -ForegroundColor White
Write-Host ""
Write-Warn "Self-signed cert: your browser will show a security warning — that's expected."
Write-Host ""
Write-Host "  Useful commands:" -ForegroundColor Gray
Write-Host "    docker compose logs -f          # tail all logs"
Write-Host "    docker compose exec php bash    # shell into PHP container"
Write-Host "    docker compose down             # stop everything"
Write-Host "    .\deploy.ps1 -Down              # stop + remove volumes"
Write-Host ""
