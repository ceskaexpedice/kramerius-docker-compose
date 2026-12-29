#!/usr/bin/env bash
set -Eeuo pipefail

if [[ $# -ne 1 || ( "$1" != true && "$1" != false ) ]]; then
  echo "Použití: bash scripts/set_web_visibility.sh true|false" >&2
  echo "true  = zpřístupní webový vhost veřejně" >&2
  echo "false = zablokuje přístup přes webový vhost" >&2
  exit 2
fi

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
VHOST_FILE="$REPO_ROOT/mnt/containers/kramerius_httpd_proxy/vhosts/kramerius-web-client-ssl.conf"

if [[ ! -f "$VHOST_FILE" ]]; then
  echo "Apache vhost konfigurace nebyla nalezena: $VHOST_FILE" >&2
  exit 1
fi

if [[ "$1" == true ]]; then
  NEW_POLICY="granted"
else
  NEW_POLICY="denied"
fi

CURRENT_COUNT="$(sed -n '/Managed by scripts\/set_web_visibility.sh/,/<\/Location>/p' "$VHOST_FILE" | grep -Ec '^[[:space:]]*Require all (granted|denied)[[:space:]]*$' || true)"
if [[ "$CURRENT_COUNT" != 1 ]]; then
  echo "Ve vhostu se nenašla právě jedna direktiva Require all spravovaná set_web_visibility.sh." >&2
  exit 1
fi

OLD_POLICY="$(sed -n '/Managed by scripts\/set_web_visibility.sh/,/<\/Location>/p' "$VHOST_FILE" | sed -nE 's/^[[:space:]]*Require all (granted|denied)[[:space:]]*$/\1/p')"
if [[ "$OLD_POLICY" == "$NEW_POLICY" ]]; then
  echo "Webový vhost už je ve stavu '$1'."
  exit 0
fi

sed -i "/Managed by scripts\\/set_web_visibility.sh/,/<\\/Location>/s/Require all $OLD_POLICY/Require all $NEW_POLICY/" "$VHOST_FILE"

if ! sudo docker exec kramerius_httpd_proxy apachectl -t; then
  echo "Apache konfigurace není platná; vracím předchozí pravidlo." >&2
  sed -i "/Managed by scripts\\/set_web_visibility.sh/,/<\\/Location>/s/Require all $NEW_POLICY/Require all $OLD_POLICY/" "$VHOST_FILE"
  exit 1
fi

if ! sudo docker exec kramerius_httpd_proxy apachectl -k graceful; then
  echo "Apache konfigurace prošla kontrolou, ale reload selhal." >&2
  exit 1
fi

if [[ "$1" == true ]]; then
  echo "Webový vhost je veřejně přístupný přes HTTPS."
else
  echo "Přístup přes webový vhost je zablokovaný."
fi
