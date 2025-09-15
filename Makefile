.PHONY: setup build up down shell logs create-volumes gen-env env-check set-app-user create-drupal install-drupal force-empty-db reset-drupal-db fix-drush

VOLS=drupal_files mariadb_data

create-volumes:
	@for v in $(VOLS); do \
		docker volume inspect $$v >/dev/null 2>&1 || docker volume create $$v; \
	done

gen-env:
	@if [ -f .env ]; then \
		echo ".env already exists; leaving it unchanged."; \
	else \
		HOST_UID=$$(id -u); \
		HOST_GID=$$(id -g); \
		echo "APP_UID=$$HOST_UID" > .env; \
		echo "APP_GID=$$HOST_GID" >> .env; \
		echo "APP_USER=dev" >> .env; \
		echo "# Copy .env.example values for DB credentials" >> .env; \
		echo "# MARIADB_ROOT_PASSWORD=changeme" >> .env; \
		echo "# MARIADB_DATABASE=drupal" >> .env; \
		echo "# MARIADB_USER=drupal" >> .env; \
		echo "# MARIADB_PASSWORD=drupalpass" >> .env; \
		printf ".env created with APP_UID=%s APP_GID=%s (DB vars commented)\n" "$$HOST_UID" "$$HOST_GID"; \
		echo "Tip: run 'make set-app-user' to change APP_USER."; \
	fi

env-check:
	@if [ ! -f .env ]; then \
		echo "Missing .env. Copy .env.example and set required values."; \
		exit 1; \
	fi; \
	ROOT_PW=$$(grep -E '^MARIADB_ROOT_PASSWORD=' .env | cut -d'=' -f2); \
	DB_NAME=$$(grep -E '^MARIADB_DATABASE=' .env | cut -d'=' -f2); \
	DB_USER=$$(grep -E '^MARIADB_USER=' .env | cut -d'=' -f2); \
	DB_PASS=$$(grep -E '^MARIADB_PASSWORD=' .env | cut -d'=' -f2); \
	if [ -z "$$ROOT_PW" ] || [ "$$ROOT_PW" = "changeme" ]; then echo "Set MARIADB_ROOT_PASSWORD in .env"; exit 1; fi; \
	if [ -z "$$DB_NAME" ]; then echo "Set MARIADB_DATABASE in .env"; exit 1; fi; \
	if [ -z "$$DB_USER" ]; then echo "Set MARIADB_USER in .env"; exit 1; fi; \
	if [ -z "$$DB_PASS" ]; then echo "Set MARIADB_PASSWORD in .env"; exit 1; fi

set-app-user:
	@if [ ! -f .env ]; then echo ".env not found. Run 'make gen-env' first."; exit 1; fi; \
	CURR=$$(grep -E '^APP_USER=' .env | cut -d'=' -f2 || true); \
	read -r -p "APP_USER [$$CURR] : " INPUT < /dev/tty; \
	NEW=$${INPUT:-$$CURR}; \
	if [ -z "$$NEW" ]; then NEW=dev; fi; \
	if grep -qE '^APP_USER=' .env; then sed -i "s/^APP_USER=.*/APP_USER=$$NEW/" .env; else echo "APP_USER=$$NEW" >> .env; fi; \
	echo "APP_USER set to '$$NEW' in .env"

build:
	docker compose build --no-cache

up: create-volumes gen-env env-check build
	docker compose up -d --remove-orphans

setup: up

down:
	docker compose down

shell:
	@USER_NAME=$$(grep -E '^APP_USER=' .env | cut -d'=' -f2 || echo dev); \
	docker compose exec --user $$USER_NAME frankenphp bash

logs:
	docker compose logs --tail=200 -f

create-drupal:
	@USER_NAME=$$(grep -E '^APP_USER=' .env | cut -d'=' -f2 || echo dev); \
	docker compose exec --user $$USER_NAME frankenphp composer create-project drupal/cms .; \
	docker compose exec --user $$USER_NAME frankenphp composer require drush/drush

install-drupal:
	@bash ./scripts/install.sh

force-empty-db:
	@echo "Stopping compose and emptying mariadb_data volume (destructive)..."
	docker compose down
	docker run --rm -v mariadb_data:/var/lib/mysql alpine \
		sh -c "rm -rf /var/lib/mysql/* /var/lib/mysql/.[!.]* 2>/dev/null || true"
	docker compose up -d

reset-drupal-db: env-check
	@echo "Resetting drupal database in mariadb container (drops/recreates only the DB named in .env)..."
	@ROOT_PW=$$(grep -E '^MARIADB_ROOT_PASSWORD=' .env | cut -d'=' -f2); \
	DB_NAME=$$(grep -E '^MARIADB_DATABASE=' .env | cut -d'=' -f2 || echo drupal); \
	DB_USER=$$(grep -E '^MARIADB_USER=' .env | cut -d'=' -f2 || echo drupal); \
	DB_PASS=$$(grep -E '^MARIADB_PASSWORD=' .env | cut -d'=' -f2 || echo drupalpass); \
	docker compose up -d mariadb >/dev/null; \
	docker compose exec -T mariadb mysql -uroot -p"$$ROOT_PW" -e "DROP DATABASE IF EXISTS \`$$DB_NAME\`; CREATE DATABASE \`$$DB_NAME\`; GRANT ALL PRIVILEGES ON \`$$DB_NAME\`.* TO '$$DB_USER'@'%' IDENTIFIED BY '$$DB_PASS'; FLUSH PRIVILEGES;"

fix-drush:
	@echo "Installing scripts/drush-wrapper -> /app/.bin/drush inside container..."
	@mkdir -p ./.bin || true
	@cp scripts/drush-wrapper ./.bin/drush || true
	@chmod +x ./.bin/drush || true
	@CONTAINER="$$(docker compose ps -q frankenphp)"; \
	if [ -z "$$CONTAINER" ]; then echo "frankenphp container not running"; exit 1; fi; \
	# ensure dir exists and is owned by the app user inside container
	docker compose exec --user root frankenphp sh -c 'if [ -f /app/.bin ]; then rm -f /app/.bin; fi; mkdir -p /app/.bin && chown "$APP_USER":"$APP_USER" /app/.bin'; \
	# stream the wrapper into the container as APP_USER (avoids permission issues when directory is writable by that user)
	USER_NAME=$$(grep -E '^APP_USER=' .env | cut -d'=' -f2 || echo dev); \
	cat ./.bin/drush | docker compose exec --user $$USER_NAME -T frankenphp sh -c 'cat > /app/.bin/drush && chmod 0755 /app/.bin/drush'; \
	echo "Done. Verify with: docker compose exec --user $$USER_NAME frankenphp ls -la /app/.bin/drush"