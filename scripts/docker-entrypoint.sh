#!/bin/sh
set -eu

APP_FILESYSTEM_USERNAME=${APP_FILESYSTEM_USERNAME:-dev}
APP_UID=${APP_UID:-1000}
APP_GID=${APP_GID:-1000}
BASE_ENTRYPOINT=${BASE_ENTRYPOINT:-docker-php-entrypoint}
BASE_CMD=${BASE_CMD:-"--config /etc/frankenphp/Caddyfile --adapter caddyfile"}

# ensure runtime dirs exist
mkdir -p /data /config /data/caddy/certificates/local/localhost /app

# If /app is empty (no composer.json) but we baked composer.json into /opt/app-src,
# copy skeleton and run composer install into /app so the external volume receives the files.
if [ ! -f /app/composer.json ] && [ -f /opt/app-src/composer.json ]; then
  echo "Initializing /app from /opt/app-src and running composer install..."
  cp -a /opt/app-src/. /app/ || true
  # run composer install as non-root app user if possible
  if command -v gosu >/dev/null 2>&1; then
    gosu "${APP_UID}:${APP_GID}" sh -c "cd /app && composer install --no-dev --optimize-autoloader --no-interaction --prefer-dist"
  elif command -v su >/dev/null 2>&1; then
    su -s /bin/sh "${APP_FILESYSTEM_USERNAME}" -c "cd /app && composer install --no-dev --optimize-autoloader --no-interaction --prefer-dist" || true
  else
    sh -c "cd /app && composer install --no-dev --optimize-autoloader --no-interaction --prefer-dist" || true
  fi
  chown -R "${APP_UID}:${APP_GID}" /app || true
fi

# try to chown mounts so the runtime user can write (ignore failures)
chown -R "${APP_UID}:${APP_GID}" /data /config /app /home/"${APP_FILESYSTEM_USERNAME}" 2>/dev/null || true
chmod -R u+rwX /data /config 2>/dev/null || true

# helper -- run command as app user (prefer gosu, fallback to su/sh)
run_as_app_user() {
  CMD="$*"
  if command -v gosu >/dev/null 2>&1; then
    exec gosu "${APP_UID}:${APP_GID}" sh -c "${CMD}"
  elif command -v su >/dev/null 2>&1; then
    exec su -s /bin/sh "${APP_FILESYSTEM_USERNAME}" -c "exec ${CMD}"
  else
    exec sh -c "${CMD}"
  fi
}

if [ "$(id -u)" = "0" ]; then
  if [ "$#" -eq 0 ]; then
    # no args: run base entrypoint with default args as non-root user
    run_as_app_user "${BASE_ENTRYPOINT} ${BASE_CMD}"
  else
    # forward provided command (joined) as non-root user
    run_as_app_user "$*"
  fi
else
  exec "$@"
fi
