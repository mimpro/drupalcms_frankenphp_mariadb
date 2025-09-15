## Makefile for finalfranken - clean, single definitions
.PHONY: setup build up down shell logs create-volumes gen-env env-check create-drupal install-drupal force-empty-db reset-drupal-db fix-drush

MAKEFILE_DIR := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))

# gen-env: interactive .env creation with confirmation
# Prompts for APP_FILESYSTEM_USERNAME, MARIADB_* and PHP_MEMORY_LIMIT, then asks to confirm before writing.
gen-env:
	@# Overwrite check: allow non-interactive via OVERWRITE=y \
	if [ -f .env ]; then \
		if echo "$$OVERWRITE" | grep -iq "^y"; then echo "Overwriting .env (OVERWRITE=y)."; \
		else \
			read -r -p ".env exists. Overwrite? [Y/n] " OVER < /dev/tty; OVER=$${OVER:-Y}; \
			if ! echo "$$OVER" | grep -iq "^y"; then echo "Aborting."; exit 0; fi; \
		fi; \
	fi; \
	# Gather values: prompt unless CONFIRM=y or NONINTERACTIVE is set \
	if echo "$$CONFIRM" | grep -iq '^y' || [ -n "$$NONINTERACTIVE" ]; then \
		APPUSER=$${APP_FILESYSTEM_USERNAME:-dev}; \
		ROOTPW=$${MARIADB_ROOT_PASSWORD:-changeme}; \
		DBNAME=$${MARIADB_DATABASE:-drupal}; \
		DBUSER=$${MARIADB_USER:-drupal}; \
		DBPASS=$${MARIADB_PASSWORD:-drupalpass}; \
		PHPMEM=$${PHP_MEMORY_LIMIT:-512M}; \
	else \
		read -r -p "APP_FILESYSTEM_USERNAME [dev]: " APPUSER < /dev/tty; APPUSER=$${APPUSER:-dev}; \
		read -r -p "MARIADB_ROOT_PASSWORD [changeme]: " ROOTPW < /dev/tty; ROOTPW=$${ROOTPW:-changeme}; \
		read -r -p "MARIADB_DATABASE [drupal]: " DBNAME < /dev/tty; DBNAME=$${DBNAME:-drupal}; \
		read -r -p "MARIADB_USER [drupal]: " DBUSER < /dev/tty; DBUSER=$${DBUSER:-drupal}; \
		read -r -p "MARIADB_PASSWORD [drupalpass]: " DBPASS < /dev/tty; DBPASS=$${DBPASS:-drupalpass}; \
		read -r -p "PHP_MEMORY_LIMIT [512M]: " PHPMEM < /dev/tty; PHPMEM=$${PHPMEM:-512M}; \
	fi; \
	echo; echo "About to write .env with:"; \
	echo "  APP_FILESYSTEM_USERNAME=$$APPUSER"; \
	echo "  MARIADB_ROOT_PASSWORD=$$ROOTPW"; \
	echo "  MARIADB_DATABASE=$$DBNAME"; \
	echo "  MARIADB_USER=$$DBUSER"; \
	echo "  MARIADB_PASSWORD=$$DBPASS"; \
	echo "  PHP_MEMORY_LIMIT=$$PHPMEM"; \
	if echo "$$CONFIRM" | grep -iq '^y' || [ -n "$$NONINTERACTIVE" ]; then OK=y; else read -r -p "Proceed? [Y/n] " OK < /dev/tty; OK=$${OK:-Y}; fi; \
	if ! echo "$$OK" | grep -iq "^y"; then echo "Cancelled. .env not written."; exit 0; fi; \
	HOST_UID=$$(id -u); HOST_GID=$$(id -g); PRJ=$$(basename "$$PWD"); \
	printf 'APP_UID=%s\nAPP_GID=%s\nAPP_FILESYSTEM_USERNAME=%s\nMARIADB_ROOT_PASSWORD=%s\nMARIADB_DATABASE=%s\nMARIADB_USER=%s\nMARIADB_PASSWORD=%s\nPHP_MEMORY_LIMIT=%s\nCOMPOSE_PROJECT_NAME=%s\n' "$$HOST_UID" "$$HOST_GID" "$$APPUSER" "$$ROOTPW" "$$DBNAME" "$$DBUSER" "$$DBPASS" "$$PHPMEM" "$$PRJ" > .env.tmp && mv .env.tmp .env; \
	echo ".env written."

# create-volumes: use COMPOSE_PROJECT_NAME from .env (fallback to dir basename)
create-volumes:
	@if [ ! -f "$(MAKEFILE_DIR)/.env" ]; then echo ".env not found; run 'make gen-env' first"; exit 1; fi; \
	PRJ=$$(grep -E '^COMPOSE_PROJECT_NAME=' $(MAKEFILE_DIR)/.env | cut -d'=' -f2 || true); \
	if [ -z "$$PRJ" ]; then PRJ=$$(basename "$(MAKEFILE_DIR)"); fi; \
	docker volume create --name "$${PRJ}_drupal_files" >/dev/null || true; \
	docker volume create --name "$${PRJ}_mariadb_data" >/dev/null || true; \
	echo "Created/ensured volumes: $${PRJ}_drupal_files $${PRJ}_mariadb_data"

# env-check: ensure required DB vars are set
env-check:
	@if [ ! -f .env ]; then echo "Missing .env. Run 'make gen-env'"; exit 1; fi; \
	for v in MARIADB_ROOT_PASSWORD MARIADB_DATABASE MARIADB_USER MARIADB_PASSWORD; do \
		if ! grep -qE "^$$v=" .env; then echo "Set $$v in .env"; exit 1; fi; \
	 done

# (set-app-user removed) Use `make gen-env` to recreate or edit `.env` manually.

# build and run
build:
	@PHP_MEMORY_LIMIT=$$(grep -E '^PHP_MEMORY_LIMIT=' .env | cut -d'=' -f2 || echo 512M); \
	APP_FILESYSTEM_USERNAME=$$(grep -E '^APP_FILESYSTEM_USERNAME=' .env | cut -d'=' -f2 || echo dev); \
	APP_UID=$$(grep -E '^APP_UID=' .env | cut -d'=' -f2 || echo 1000); \
	APP_GID=$$(grep -E '^APP_GID=' .env | cut -d'=' -f2 || echo 1000); \
	docker compose build --no-cache --build-arg PHP_MEMORY_LIMIT="$$PHP_MEMORY_LIMIT" --build-arg APP_FILESYSTEM_USERNAME="$$APP_FILESYSTEM_USERNAME" --build-arg APP_UID="$$APP_UID" --build-arg APP_GID="$$APP_GID"


setup-docker: gen-env create-volumes env-check build
	docker compose up -d --remove-orphans

up: docker compose up -d --remove-orphans

down:
	docker compose down

shell:
	@USER_NAME=$$(grep -E '^APP_FILESYSTEM_USERNAME=' .env | cut -d'=' -f2 || echo dev); \
	APP_UID=$$(grep -E '^APP_UID=' .env | cut -d'=' -f2 || echo 1000); \
	APP_GID=$$(grep -E '^APP_GID=' .env | cut -d'=' -f2 || echo 1000); \
	if docker compose exec -T frankenphp sh -lc "id -u \"$$USER_NAME\" >/dev/null 2>&1"; then USER_FLAG="--user $$USER_NAME"; else USER_FLAG="--user $$APP_UID:$$APP_GID"; fi; \
	docker compose exec $$USER_FLAG frankenphp bash

logs:
	docker compose logs --tail=200 -f

create-drupal:
	@USER_NAME=$$(grep -E '^APP_FILESYSTEM_USERNAME=' .env | cut -d'=' -f2 || echo dev); \
	APP_UID=$$(grep -E '^APP_UID=' .env | cut -d'=' -f2 || echo 1000); \
	APP_GID=$$(grep -E '^APP_GID=' .env | cut -d'=' -f2 || echo 1000); \
	if docker compose exec -T frankenphp sh -lc "id -u \"$$USER_NAME\" >/dev/null 2>&1"; then USER_FLAG="--user $$USER_NAME"; else USER_FLAG="--user $$APP_UID:$$APP_GID"; fi; \
	docker compose exec $$USER_FLAG frankenphp composer create-project --prefer-dist drupal/cms .; \
	docker compose exec $$USER_FLAG frankenphp composer require drush/drush --no-interaction --prefer-dist; \
	$(MAKE) fix-drush

fix-drush:
	@echo "Installing scripts/drush-wrapper -> /app/.bin/drush inside container..."; \
	mkdir -p ./.bin || true; \
	cp scripts/drush-wrapper ./.bin/drush || true; \
	chmod +x ./.bin/drush || true; \
	CONTAINER="$$(docker compose ps -q frankenphp)"; \
	if [ -z "$$CONTAINER" ]; then echo "frankenphp container not running"; exit 1; fi; \
	docker compose exec --user root frankenphp sh -c 'if [ -f /app/.bin ]; then rm -f /app/.bin; fi; mkdir -p /app/.bin'; \
	USER_NAME=$$(grep -E '^APP_FILESYSTEM_USERNAME=' .env | cut -d'=' -f2 || echo dev); \
	APP_UID=$$(grep -E '^APP_UID=' .env | cut -d'=' -f2 || echo 1000); \
	APP_GID=$$(grep -E '^APP_GID=' .env | cut -d'=' -f2 || echo 1000); \
	if docker compose exec -T frankenphp sh -lc "id -u \"$$USER_NAME\" >/dev/null 2>&1"; then USER_FLAG="--user $$USER_NAME"; CHOWN_USER="$$USER_NAME:$$USER_NAME"; else USER_FLAG="--user $$APP_UID:$$APP_GID"; CHOWN_USER="$$APP_UID:$$APP_GID"; fi; \
	docker compose exec --user root frankenphp chown "$$CHOWN_USER" /app/.bin || true; \
	cat ./.bin/drush | docker compose exec $$USER_FLAG -T frankenphp sh -c 'cat > /app/.bin/drush && chmod 0755 /app/.bin/drush'; \
	echo "Done. Verify: docker compose exec --user $$USER_NAME frankenphp ls -la /app/.bin/drush"

install-drupal:
	@bash ./scripts/install.sh

reset-db:
	@sh ./scripts/reset-db.sh