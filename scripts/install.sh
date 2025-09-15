#!/bin/sh
set -eu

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
ADMIN_PASS=$(prompt "Admin password" "admin")
DB_URL=$(prompt "DB URL" "mysql://drupal:drupalpass@mariadb/drupal")

# run drush inside container with chosen values
docker compose exec --user dev frankenphp ./vendor/bin/drush site:install \
  --site-name="$(printf '%s' "$SITE_NAME")" \
  --account-name="$(printf '%s' "$ADMIN_USER")" \
  --account-pass="$(printf '%s' "$ADMIN_PASS")" \
  --db-url="$(printf '%s' "$DB_URL")" -y

docker compose exec --user dev frankenphp ./vendor/bin/drush cr