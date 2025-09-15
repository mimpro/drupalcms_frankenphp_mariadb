#!/bin/sh
set -eu

if [ ! -f .env ]; then
  echo "Missing .env — run 'make gen-env' or create .env"
  exit 1
fi

DB_NAME=$(grep -E '^MARIADB_DATABASE=' .env | cut -d'=' -f2- || true)
ROOT_PW=$(grep -E '^MARIADB_ROOT_PASSWORD=' .env | cut -d'=' -f2- || true)

if [ -z "$DB_NAME" ]; then
  echo "MARIADB_DATABASE not set in .env"
  exit 1
fi
if [ -z "$ROOT_PW" ]; then
  echo "MARIADB_ROOT_PASSWORD not set in .env"
  exit 1
fi

echo "Dropping and recreating database: $DB_NAME"

# Try to use mariadb container's mysql client
if docker compose exec -T mariadb sh -c "which mysql >/dev/null 2>&1"; then
  printf 'DROP DATABASE IF EXISTS `%s`; CREATE DATABASE `%s` CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;\n' "$DB_NAME" "$DB_NAME" |
    docker compose exec -T -i mariadb sh -c "MYSQL_PWD='$ROOT_PW' mysql -u root"
else
  # Fallback: run a temporary mariadb client container on the compose network
  if [ -f .env ]; then PRJ=$(grep -E '^COMPOSE_PROJECT_NAME=' .env | cut -d'=' -f2 || true); else PRJ=""; fi
  if [ -z "$PRJ" ]; then PRJ=$(basename "$PWD"); fi
  NET="${PRJ}_default"
  echo "Using temporary mariadb client container on network: $NET"
  printf 'DROP DATABASE IF EXISTS `%s`; CREATE DATABASE `%s` CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;\n' "$DB_NAME" "$DB_NAME" |
    docker run --rm -i --network "$NET" mariadb:10.11 sh -c "MYSQL_PWD='$ROOT_PW' mysql -h mariadb -u root"
fi
