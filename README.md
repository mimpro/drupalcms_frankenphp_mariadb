# finalfranken — FrankenPHP + MariaDB (quickstart)

This directory contains a small Docker Compose + Makefile workflow for local Drupal
development using FrankenPHP and MariaDB.

Main commands (run in `finalfranken/`):

- **`make setup-docker`** — create volumes, generate `.env` (via `gen-env`), build images and start the stack. You can start to access into shell by **`make shell`** to use git for managing files.

- **`make create-drupal`** — OPTIONAL: run `composer create-project drupal/cms .` inside the app container (creates the project files in the `drupal_files` volume).

- **`make install-drupal`** — run the interactive Drush site installer inside the app container (uses values from `.env`).

 - **`make reset-db`** — safely drop & recreate only the configured Drupal database (useful if you want to reinstall drupal without manual db clearing).

Quick example

1. Create and start the stack:

```bash
cd my_install_dir
make setup-docker
make shell // gets in the project root
```

2. Create project files with Composer:

```bash
make create-drupal
```

3. Install Drupal:

```bash
make install-drupal
```

4. If you need to reset the DB (safe):

```bash
make reset-db
```

Notes

- If you truly want to wipe the entire MariaDB data volume (destructive), use `make force-empty-db`.
- `make gen-env` interactively creates `.env` with `APP_FILESYSTEM_USERNAME` and DB credentials. Keep `.env` out of git.
- If you change `APP_FILESYSTEM_USERNAME` in `.env`, rebuild the image so the named user exists inside the image (`make build` then `make up`).

Files of interest

- `Makefile` — main developer tasks and onboarding targets.
- `docker-compose.yml` — services and named volumes.
- `Dockerfile.frankenphp` — image build with non-root user build args.
- `scripts/install.sh` — runs Drush site:install using `.env` values.
- `scripts/reset-db.sh` — helper used by `make reset-db`.

If you want a shorter README or additional examples, tell me which sections to keep and I'll update it.