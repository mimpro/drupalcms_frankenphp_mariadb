# geminidocker (FrankenPHP + MariaDB)

Minimal development Docker setup for a Drupal distribution using FrankenPHP + MariaDB.

Quick overview
- Project uses docker compose and a small Makefile to manage common tasks.
- Two named volumes are used: `drupal_files` (app files) and `mariadb_data` (database).
- Makefile recipes create a .env with sane defaults, build images, bring services up, and provide helpers for Drupal install and drush.

Requirements
- Docker (engine + compose v2)
- Make
- Host should have a POSIX shell

**Quick Start**

1. Start everything (creates volumes, writes `.env`, builds and starts services)

  ```bash
  make setup
  ```

2. Open a bash shell in the app container (uses `APP_USER` from `.env`, default `dev`)

  ```bash
  make shell
  ```

**Creating / Installing Drupal**

- Create a new Drupal project in the mounted volume (runs `composer create-project`):

  ```bash
  make create-drupal
  ```

- Interactive site install (prompts shown, runs `drush` inside container):

  ```bash
  make install-drupal
  ```

Makefile useful targets

- make setup          — create volumes, generate .env, build images, start services

- make shell          — open a bash shell in the frankenphp container (user `dev`)

- make create-drupal  — run `composer create-project drupal/cms .` inside the container

- make install-drupal — interactive installer script (prompts read from your terminal)

- make logs           — tail service logs

- make force-empty-db — destructive: empties mariadb_data (files removed)

- make reset-drupal-db— drop & recreate the configured database only (reads .env)

- make fix-drush      — installs a small drush wrapper at `./.bin/drush` and deploys it into the container

Drush wrapper
- A lightweight wrapper is written to `./.bin/drush`. It walks up parent directories to find `vendor/bin/drush` and execs it.
- After running `make fix-drush` the wrapper is copied into the container at `/app/.bin/drush` and made executable. Optionally add `~/.local/bin` to your PATH so host `drush` runs the wrapper:
  export PATH="$HOME/.local/bin:$PATH"

Notes about volumes and /app content
- Docker copies image files into an empty named volume when the volume is first mounted at the same path. If you mount the volume at `/app` the entire app tree is persisted.
- To test a truly fresh image filesystem, stop the stack and remove or empty `drupal_files`:
  docker compose down
  docker volume rm drupal_files
  make setup

Permissions and PHP memory
- `make gen-env` writes APP_UID/APP_GID values to `.env`. Make sure these match the user you want inside the container.
- If drush/site-install runs out of memory, the scripts use `php -d memory_limit=512M` when invoking drush; increase if needed or change the image PHP ini.

Where to look
- Makefile — /home/dudy/geminidocker/Makefile
- Compose file — /home/dudy/geminidocker/docker-compose.yml
- Dockerfile — /home/dudy/geminidocker/Dockerfile.frankenphp
- Interactive installer — /home/dudy/geminidocker/scripts/install.sh
- Drush wrapper (host) — /home/dudy/geminidocker/scripts/drush-wrapper

If you want the README trimmed further for distribution (or turned into a short quickstart), tell me which parts to keep and I will produce a smaller version.