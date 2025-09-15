#!/bin/sh
set -eu

NONINTERACTIVE=${NONINTERACTIVE:-}

get_env() {
  # usage: get_env VAR_NAME DEFAULT
  VAR_NAME=$1
  DEFAULT=$2
  if [ -f .env ]; then
    VAL=$(grep -E "^${VAR_NAME}=" .env | cut -d'=' -f2- || true)
  else
    VAL=""
  fi
  if [ -z "${VAL}" ]; then
    printf '%s' "$DEFAULT"
  else
    printf '%s' "$VAL"
  fi
}

get_or_prompt() {
  # usage: get_or_prompt VAR_NAME DEFAULT
  VAR_NAME=$1
  DEFAULT=$2
  CURRENT=$(eval "printf '%s' \"\${$VAR_NAME:-}\"")
  if [ -n "$NONINTERACTIVE" ]; then
    if [ -n "$CURRENT" ]; then
      printf '%s' "$CURRENT"
    else
      printf '%s' "$DEFAULT"
    fi
  else
    printf "%s [%s]: " "$VAR_NAME" "$DEFAULT" > /dev/tty
    IFS= read -r ans < /dev/tty || true
    if [ -z "$ans" ]; then
      printf '%s' "$DEFAULT"
    else
      printf '%s' "$ans"
    fi
  fi
}

prompt() {
  var_name=$1
  default=$2
  # print prompt to the terminal and read answer from the terminal
  printf "%s [%s]: " "$var_name" "$default" > /dev/tty
  IFS= read -r ans < /dev/tty || true
  if [ -z "$ans" ]; then
    echo "$default"
  else
    echo "$ans"
  fi
}

SITE_NAME=$(get_or_prompt SITE_NAME "Drupal")
ADMIN_USER=$(get_or_prompt ADMIN_USER "admin")
ADMIN_PASS=$(get_or_prompt ADMIN_PASS "adminpass")

# derive defaults from .env
DB_USER=$(get_env MARIADB_USER drupal)
DB_PASS=$(get_env MARIADB_PASSWORD drupalpass)
DB_NAME=$(get_env MARIADB_DATABASE drupal)
APP_FS_USER=$(get_env APP_FILESYSTEM_USERNAME dev)
APP_UID=$(get_env APP_UID 1000)
APP_GID=$(get_env APP_GID 1000)

# Build a suitable --user flag: prefer named user if present, else UID:GID
USER_FLAG="--user ${APP_FS_USER}"
if ! docker compose exec -T frankenphp sh -lc "id -u '${APP_FS_USER}' >/dev/null 2>&1"; then
  USER_FLAG="--user ${APP_UID}:${APP_GID}"
fi

DB_URL_DEFAULT="mysql://${DB_USER}:${DB_PASS}@mariadb/${DB_NAME}"
DB_URL=$(get_or_prompt DB_URL "$DB_URL_DEFAULT")

# run drush inside container with chosen values
# Ensure the database is empty/ready. Prefer using the mariadb container's mysql client.
echo "Ensuring the MariaDB database is empty and ready...";
if docker compose exec -T mariadb sh -lc "which mysql >/dev/null 2>&1"; then
  # Run drop/create database commands from the mariadb container
  docker compose exec -T mariadb sh -lc "mysql -u\"root\" -p\"$$(grep -E '^MARIADB_ROOT_PASSWORD=' .env | cut -d'=' -f2)\" -e 'DROP DATABASE IF EXISTS \"${DB_NAME}\"; CREATE DATABASE \"${DB_NAME}\" CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;'" || true
else
  echo "Warning: mariadb container has no mysql client available; proceeding and hoping DB is empty." >&2
fi

docker compose exec $USER_FLAG frankenphp ./vendor/bin/drush site:install \
  --site-name="$(printf '%s' "$SITE_NAME")" \
  --account-name="$(printf '%s' "$ADMIN_USER")" \
  --account-pass="$(printf '%s' "$ADMIN_PASS")" \
  --db-url="$(printf '%s' "$DB_URL")" -y

docker compose exec $USER_FLAG frankenphp ./vendor/bin/drush cr