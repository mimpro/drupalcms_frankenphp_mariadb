#!/bin/sh
set -eu

ENV_FILE=".env"
EXAMPLE_FILE=".env.example"

fail() { echo "$*" >&2; exit 1; }

[ -f "$ENV_FILE" ] || fail ".env not found; run 'make gen-env' first."

get_example() {
  key="$1"
  if [ -f "$EXAMPLE_FILE" ]; then
    # accept commented or uncommented lines
    grep -E "^[#[:space:]]*$key=" "$EXAMPLE_FILE" | head -n1 | sed -E "s/^[#[:space:]]*$key=//" || true
  fi
}

get_current() {
  key="$1"
  grep -E "^[#[:space:]]*$key=" "$ENV_FILE" | head -n1 | sed -E "s/^[#[:space:]]*$key=//" || true
}

prompt() {
  key="$1"; default="$2"
  printf "%s [%s]: " "$key" "$default" > /dev/tty
  IFS= read -r val < /dev/tty || true
  if [ -z "$val" ]; then
    printf '%s' "$default"
  else
    printf '%s' "$val"
  fi
}

TMP=".env.tmp.$$"
# copy all lines except MARIADB_* (including commented)
grep -Ev '^[#[:space:]]*(MARIADB_ROOT_PASSWORD|MARIADB_DATABASE|MARIADB_USER|MARIADB_PASSWORD)=' "$ENV_FILE" > "$TMP" || true

# determine defaults
MR=$(get_current MARIADB_ROOT_PASSWORD)
MR=${MR:-$(get_example MARIADB_ROOT_PASSWORD)}
MR=${MR:-changeme}
MD=$(get_current MARIADB_DATABASE)
MD=${MD:-$(get_example MARIADB_DATABASE)}
MD=${MD:-drupal}
MU=$(get_current MARIADB_USER)
MU=${MU:-$(get_example MARIADB_USER)}
MU=${MU:-drupal}
MP=$(get_current MARIADB_PASSWORD)
MP=${MP:-$(get_example MARIADB_PASSWORD)}
MP=${MP:-drupalpass}

MR_VAL=$(prompt MARIADB_ROOT_PASSWORD "$MR")
MD_VAL=$(prompt MARIADB_DATABASE "$MD")
MU_VAL=$(prompt MARIADB_USER "$MU")
MP_VAL=$(prompt MARIADB_PASSWORD "$MP")

cat >> "$TMP" <<EOF
MARIADB_ROOT_PASSWORD=$MR_VAL
MARIADB_DATABASE=$MD_VAL
MARIADB_USER=$MU_VAL
MARIADB_PASSWORD=$MP_VAL
EOF

mv "$TMP" "$ENV_FILE"
echo ".env updated with DB values."
