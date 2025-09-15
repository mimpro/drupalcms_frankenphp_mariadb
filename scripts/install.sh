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

# Admin creds will be requested only when needed (after install type selection)


# derive defaults from .env
DB_USER=$(get_env MARIADB_USER drupal)
DB_PASS=$(get_env MARIADB_PASSWORD drupalpass)
DB_NAME=$(get_env MARIADB_DATABASE drupal)
APP_FS_USER=$(get_env APP_FILESYSTEM_USERNAME dev)
APP_UID=$(get_env APP_UID 1000)
APP_GID=$(get_env APP_GID 1000)
ROOT_PW=$(get_env MARIADB_ROOT_PASSWORD changeme)

# Build a suitable --user flag: prefer named user if present, else UID:GID
USER_FLAG="--user ${APP_FS_USER}"
if ! docker compose exec -T frankenphp sh -lc "id -u '${APP_FS_USER}' >/dev/null 2>&1"; then
  USER_FLAG="--user ${APP_UID}:${APP_GID}"
fi

DB_URL_DEFAULT="mysql://${DB_USER}:${DB_PASS}@mariadb/${DB_NAME}"
#DB_URL=$(get_or_prompt DB_URL "$DB_URL_DEFAULT")

# run drush inside container with chosen values
# Prompt for installation type first
echo "Choose installation type:"
echo "  [1] Drupal CORE"
echo "  [2] Drupal CMS (recommended)"
echo "  "
printf "INSTALL_TYPE [2]: " > /dev/tty
IFS= read -r input_install_type < /dev/tty || true
case "${input_install_type:-2}" in
  1) INPUT_INSTALL_TYPE="core" ;;
  2) INPUT_INSTALL_TYPE="cms" ;;
  core) INPUT_INSTALL_TYPE="core" ;;
  cms) INPUT_INSTALL_TYPE="cms" ;;
  *) INPUT_INSTALL_TYPE="cms" ;;
esac

INPUT_CMS_ACTION="n/a"
if [ "${INPUT_INSTALL_TYPE}" = "cms" ]; then
  echo "  "
  echo "Choose CMS action:"
  echo "  [1] Setup recipe now (print DB credentials and exit)"
  echo "  [2] Setup recipe later (perform automated install now)"
  echo "  "
  printf "CMS_ACTION [1]: " > /dev/tty
  IFS= read -r input_cms_action < /dev/tty || true
  case "${input_cms_action:-1}" in
    1) INPUT_CMS_ACTION="print_and_exit" ;;
    2) INPUT_CMS_ACTION="install_now" ;;
    print_and_exit) INPUT_CMS_ACTION="print_and_exit" ;;
    install_now) INPUT_CMS_ACTION="install_now" ;;
    *) INPUT_CMS_ACTION="print_and_exit" ;;
  esac
fi

# If user chose to just print credentials and exit, do so now (no drush)
if [ "${INPUT_CMS_ACTION}" = "print_and_exit" ]; then
  echo
  echo "Use the following DB credentials in the web installer:"
  echo "  Database host: mariadb"
  echo "  Database name: ${DB_NAME}"
  echo "  Database user: ${DB_USER}"
  echo "  Database password: ${DB_PASS}"
  echo
  exit 0
fi

# Now, for any path that continues to automated install, ask admin creds
ADMIN_USER=$(get_or_prompt ADMIN_USER "admin")
ADMIN_PASS=$(get_or_prompt ADMIN_PASS "adminpass")
DB_URL="$DB_URL_DEFAULT"

# Ensure the database is empty/ready. Prefer using the mariadb container's mysql client.
echo "Ensuring the MariaDB database is empty and ready...";
if docker compose exec -T mariadb sh -lc "which mysql >/dev/null 2>&1"; then
  docker compose exec -T mariadb mysql -u root -p"${ROOT_PW}" -e "DROP DATABASE IF EXISTS \`${DB_NAME}\`; CREATE DATABASE \`${DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;" || true
else
  # Optionally show a non-alarming notice about the missing mysql client
  if [ -z "${QUIET_DB_CLIENT_WARN:-}" ]; then
    echo "Note: mariadb container does not include the mysql client. Continuing without DB client checks." >&2
  echo "If the database is not prepared, run: make reset-db" >&2
  fi
fi

# Decide site name: prompt for Core installs, use default for CMS automated installs
if [ "${INPUT_INSTALL_TYPE}" = "core" ]; then
  SITE_NAME=$(get_or_prompt SITE_NAME "Drupal")
else
  SITE_NAME="Drupal"
fi

# Helper to run drush and filter the specific 'Program mysql not found' warning line
run_drush_filtered() {
  CMD="$1"
  docker compose exec $USER_FLAG frankenphp sh -lc "${CMD} 2>&1 | sed '/Program mysql not found/d'"
}

if [ "${INPUT_INSTALL_TYPE}" = "cms" ] || [ "${INPUT_INSTALL_TYPE}" = "core" ]; then
  if [ "${INPUT_INSTALL_TYPE}" = "cms" ]; then
    echo "Performing automated CMS install with site name: ${SITE_NAME}"
    echo "Database credentials (for reference):"
    echo "  Database host: mariadb"
    echo "  Database name: ${DB_NAME}"
    echo "  Database user: ${DB_USER}"
    echo "  Database password: ${DB_PASS}"
    DRUSH_CMD="./vendor/bin/drush site:install --site-name=\"$(printf '%s' \"$SITE_NAME\")\" --account-name=\"$(printf '%s' \"$ADMIN_USER\")\" --account-pass=\"$(printf '%s' \"$ADMIN_PASS\")\" --db-url=\"$(printf '%s' \"$DB_URL\")\" -y"
    run_drush_filtered "${DRUSH_CMD}"
  else
    echo "Performing Core install (standard profile) with site name: ${SITE_NAME}"
    DRUSH_CMD="./vendor/bin/drush site:install standard --site-name=\"$(printf '%s' \"$SITE_NAME\")\" --account-name=\"$(printf '%s' \"$ADMIN_USER\")\" --account-pass=\"$(printf '%s' \"$ADMIN_PASS\")\" --db-url=\"$(printf '%s' \"$DB_URL\")\" -y"
    run_drush_filtered "${DRUSH_CMD}"
  fi
else
  echo "Unknown install type: ${INPUT_INSTALL_TYPE}. Supported: cms, core"
  exit 1
fi

docker compose exec $USER_FLAG frankenphp ./vendor/bin/drush cr