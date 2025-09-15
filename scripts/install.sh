#!/bin/sh
set -eu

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

SITE_NAME=$(prompt "Site name" "Drupal")
ADMIN_USER=$(prompt "Admin user" "admin")
ADMIN_PASS=$(prompt "Admin password" "changeme")

# derive defaults from .env
DB_USER=$(get_env MARIADB_USER drupal)
DB_PASS=$(get_env MARIADB_PASSWORD drupalpass)
DB_NAME=$(get_env MARIADB_DATABASE drupal)
APP_USER=$(get_env APP_USER dev)

DB_URL_DEFAULT="mysql://${DB_USER}:${DB_PASS}@mariadb/${DB_NAME}"
DB_URL=$(prompt "DB URL" "$DB_URL_DEFAULT")

# run drush inside container with chosen values
docker compose exec --user "$APP_USER" frankenphp ./vendor/bin/drush site:install \
  --site-name="$(printf '%s' "$SITE_NAME")" \
  --account-name="$(printf '%s' "$ADMIN_USER")" \
  --account-pass="$(printf '%s' "$ADMIN_PASS")" \
  --db-url="$(printf '%s' "$DB_URL")" -y

docker compose exec --user "$APP_USER" frankenphp ./vendor/bin/drush cr