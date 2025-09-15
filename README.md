# Drupal on FrankenPHP + MariaDB (quickstart)

This directory contains a small Docker Compose + Makefile workflow for local Drupal
development using FrankenPHP and MariaDB, without DDEV. So this also can be a good start for production environment with some more configuration later.

This made easier for command, by using Makefile. But the actual code especially docker commands can be used if you need. 


Quick example (first clone this git to your_install_dir ./ )

1. Create and start the stack:

```bash
cd your_install_dir
make setup-docker #// you will need to set your environment configuration, just by prompt
make shell #// gets in the project root. This may okay if you want to import your project from remote or git
```

2. [Optional] Create project files with Composer:

```bash
make create-drupal #// you can choose to install Drupal Core or Drupal CMS
```

3. Install Drupal:

```bash
make install-drupal #// you can choose to install Drupal Core or Drupal CMS by only prompt
```

4. If you need to reset the DB (safe):

```bash
make reset-db #// you may reset-db to re install, just run make install-drupal and reconfigure your installation.
```

Notes


- `make gen-env` interactively creates `.env` with `APP_FILESYSTEM_USERNAME` and DB credentials. Keep `.env` out of git.

- If you change `APP_FILESYSTEM_USERNAME` in `.env`, rebuild the image so the named user exists inside the image (`make build` then `make up`).

Files of interest

- `Makefile` — main developer tasks and onboarding targets.
- `docker-compose.yml` — services and named volumes.
- `Dockerfile.frankenphp` — image build with non-root user build args.
- `scripts/install.sh` — runs Drush site:install using `.env` values.
- `scripts/reset-db.sh` — helper used by `make reset-db`.
