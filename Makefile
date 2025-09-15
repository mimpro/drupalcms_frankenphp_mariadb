.PHONY: setup build up down shell logs create-volumes gen-env

VOLS=drupal_files mariadb_data

create-volumes:
	@for v in $(VOLS); do \
		docker volume inspect $$v >/dev/null 2>&1 || docker volume create $$v; \
	done

gen-env:
	@HOST_UID=$$(id -u); \
	HOST_GID=$$(id -g); \
	echo "APP_UID=$$HOST_UID" > .env; \
	echo "APP_GID=$$HOST_GID" >> .env; \
	echo "APP_USER=dev" >> .env; \
	echo "MARIADB_ROOT_PASSWORD=rootpass" >> .env; \
	echo "MARIADB_DATABASE=drupal" >> .env; \
	echo "MARIADB_USER=drupal" >> .env; \
	echo "MARIADB_PASSWORD=drupalpass" >> .env; \
	printf ".env written with APP_UID=%s APP_GID=%s\n" "$$HOST_UID" "$$HOST_GID"

build:
	docker compose build --no-cache

up: create-volumes gen-env build
	docker compose up -d --remove-orphans

setup: up

down:
	docker compose down

shell:
	docker compose exec --user dev frankenphp bash

logs:
	docker compose logs --tail=200 -f

create-drupal:
	docker compose exec --user dev frankenphp composer create-project drupal/cms .
	docker compose exec --user dev frankenphp composer require drush/drush

install-drupal:
	@bash ./scripts/install.sh

force-empty-db:
	@echo "Stopping compose and emptying mariadb_data volume (destructive)..."
	docker compose down
	docker run --rm -v mariadb_data:/var/lib/mysql alpine \
		sh -c "rm -rf /var/lib/mysql/* /var/lib/mysql/.[!.]* 2>/dev/null || true"
	docker compose up -d

reset-drupal-db:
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
	# ensure dir exists and is owned by dev
	docker compose exec --user root frankenphp sh -c 'if [ -f /app/.bin ]; then rm -f /app/.bin; fi; mkdir -p /app/.bin && chown dev:dev /app/.bin'; \
	# stream the wrapper into the container as dev (avoids permission issues when directory is writable by dev)
	cat ./.bin/drush | docker compose exec --user dev -T frankenphp sh -c 'cat > /app/.bin/drush && chmod 0755 /app/.bin/drush'; \
	echo "Done. Verify with: docker compose exec --user dev frankenphp ls -la /app/.bin/drush"