# Laravel Docker Stack — Windows

A production-ready Laravel deployment running on Docker Desktop for Windows.

## Stack

| Container | Image | Role |
|---|---|---|
| `laravel_nginx` | nginx:1.25-alpine | Reverse proxy, SSL termination, static files |
| `laravel_php` | php:8.4-fpm-alpine (custom) | PHP-FPM application server |
| `laravel_mysql` | mysql:8.0 | Database |

## Project Structure

```
.
├── app/                    # Laravel application (git-ignored contents)
├── config/
│   └── nginx.conf          # Nginx virtual host config
├── docker/
│   ├── php/
│   │   ├── Dockerfile      # PHP 8.4-fpm + extensions + Composer
│   │   ├── php.ini         # Production PHP settings (opcache, limits)
│   │   └── www.conf        # PHP-FPM pool (dynamic, 20 workers)
│   └── mysql/
│       └── my.cnf          # MySQL tuning (InnoDB, slow query log)
├── scripts/
│   ├── generate-ssl.sh     # Generate self-signed SSL via Docker
│   └── laravel-init.sh     # Bootstrap Laravel inside the PHP container
├── ssl/                    # SSL certificates (not committed)
├── .env.deploy             # Environment variable defaults
├── docker-compose.yml      # Service definitions
└── deploy.ps1              # One-command Windows deployment
```

## Prerequisites

- [Docker Desktop](https://www.docker.com/products/docker-desktop/) running
- PowerShell (built into Windows)

## First-time Setup

### 1. Configure environment

```powershell
Copy-Item .env.deploy .env.deploy.local
notepad .env.deploy.local
```

At minimum, change the passwords:

```bash
MYSQL_ROOT_PASSWORD="your-root-password"
DB_PASSWORD="your-app-db-password"
```

### 2. Deploy

```powershell
.\deploy.ps1
```

The script will:
1. Create a fresh Laravel project in `./app/` (skipped if already present)
2. Generate a self-signed SSL certificate in `./ssl/`
3. Build the PHP image and start all three containers
4. Wait for MySQL to be healthy
5. Configure `.env`, generate the app key, run migrations, cache config/routes/views

### 3. Open in browser

```
https://localhost
```

Your browser will warn about the self-signed certificate — click "Advanced → Proceed".

---

## Day-to-day Commands

```powershell
# Tail logs from all containers
docker compose --env-file .env.deploy logs -f

# Shell into the PHP container
docker compose --env-file .env.deploy exec php bash

# Run an Artisan command
docker compose --env-file .env.deploy exec php php artisan <command>

# Run Composer
docker compose --env-file .env.deploy exec php composer <command>

# Stop containers (keep database volume)
docker compose --env-file .env.deploy down

# Stop and wipe everything including the database
.\deploy.ps1 -Down
```

## Re-deploying After Code Changes

```powershell
# Pull latest code, clear caches, re-migrate
docker compose --env-file .env.deploy exec php php artisan migrate --force
docker compose --env-file .env.deploy exec php php artisan optimize
```

## Deploying Your Own Laravel App

Set `LARAVEL_REPO` in `.env.deploy.local` before running `deploy.ps1`:

```bash
LARAVEL_REPO="https://github.com/you/your-app.git"
LARAVEL_BRANCH="main"
```

The deploy script will clone it into `./app/` instead of creating a fresh project.

## SSL Notes

The self-signed certificate is valid for 365 days and covers the `DOMAIN` value set in `.env.deploy`. For a real domain with a trusted certificate, set `DOMAIN` to your domain and replace the files in `./ssl/` with your actual cert chain and private key:

```
ssl/fullchain.pem   # certificate + intermediates
ssl/privkey.pem     # private key
ssl/dhparam.pem     # DH params (generate once: openssl dhparam -out ssl/dhparam.pem 2048)
```

## Known Behaviours

- `docker compose` commands require `--env-file .env.deploy` because Docker Compose only auto-loads a file named `.env`. The deploy script handles this automatically.
- Symlinks inside Windows-mounted volumes require running `ln -s` as root inside the container. The `laravel-init.sh` script handles this.
- The `ssl;C` phantom directory can appear if SSL generation is run from Git Bash without `MSYS_NO_PATHCONV=1`. The `deploy.ps1` script sets this automatically.
