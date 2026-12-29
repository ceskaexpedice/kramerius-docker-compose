#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"

# Deployment-specific settings. Keep these here instead of .env so they stay
# separate from the environment variables consumed by the running services.
INSTALLATION_TYPE="single" # single, cloud or cdk
INSTALLATION_VERSION="7.2.6"
SOLR_URL="http://127.0.0.1:8983/solr"
SINGLE_DATA_DIR="$REPO_ROOT/mnt/containers/solr/data"
DEFAULT_NUM_SHARDS=1
DEFAULT_SEARCH_NUM_SHARDS=3
DEFAULT_REPLICATION_FACTOR=1
WAIT_TIMEOUT=120
INSTALLATION_URL="" # Empty uses the GitHub release URL derived from INSTALLATION_VERSION.

usage() {
  cat <<'EOF'
Usage: bash scripts/solr_setup.sh [--non-interactive]

Edit the deployment settings at the top of this script. During an interactive
run, press Enter to use each default core or collection name, or enter "-" to
skip it. --non-interactive uses every default name.
EOF
}

INTERACTIVE=1
case "${1:-}" in
  "") ;;
  --non-interactive) INTERACTIVE=0 ;;
  -h|--help) usage; exit 0 ;;
  *) usage >&2; exit 2 ;;
esac

SOLR_URL="${SOLR_URL%/}"
DOWNLOAD_URL="$INSTALLATION_URL"
if [[ -z "$DOWNLOAD_URL" ]]; then
  DOWNLOAD_URL="https://github.com/ceskaexpedice/kramerius/releases/download/v${INSTALLATION_VERSION}/installation.zip"
fi

case "$INSTALLATION_TYPE" in
  single) BUNDLE_DIR="solr-9.x"; MODE="single" ;;
  cloud) BUNDLE_DIR="solr-9.x.cloud"; MODE="cloud" ;;
  cdk) BUNDLE_DIR="solr-9.x.cdk"; MODE="cloud" ;;
  *) echo "Neplatné INSTALLATION_TYPE '$INSTALLATION_TYPE' (single, cloud, cdk)." >&2; exit 2 ;;
esac

for command_name in curl python3; do
  if ! command -v "$command_name" >/dev/null 2>&1; then
    echo "Chybí požadovaný příkaz: $command_name" >&2
    exit 1
  fi
done

if [[ "$MODE" == single ]]; then
  SINGLE_DATA_DIR="$(mkdir -p "$SINGLE_DATA_DIR" && cd "$SINGLE_DATA_DIR" && pwd)"
fi

declare -a ROLES=()
if [[ "$INSTALLATION_TYPE" == cdk ]]; then
  ROLES=(search updates reharvest)
else
  ROLES=(kapp-sync logs monitor processing sdnnt-sync search)
fi

declare -a SELECTED_NAMES=()
declare -a SELECTED_SHARDS=()
declare -a SELECTED_REPLICAS=()
selected_count=0
for i in "${!ROLES[@]}"; do
  role="${ROLES[$i]}"
  default_name="$role"

  if [[ "$INTERACTIVE" == 1 ]]; then
    if [[ "$MODE" == single ]]; then
      prompt_label="Solr core"
    else
      prompt_label="Solr kolekce"
    fi
    read -r -p "$prompt_label '$role' [$default_name] (Enter = výchozí, - = přeskočit): " requested_name
    [[ -n "$requested_name" ]] || requested_name="$default_name"
  else
    requested_name="$default_name"
  fi

  if [[ "$requested_name" == "-" ]]; then
    SELECTED_NAMES+=("")
    SELECTED_SHARDS+=("")
    SELECTED_REPLICAS+=("")
    printf 'Přeskakuji %s.\n' "$role"
    continue
  fi
  if [[ ! "$requested_name" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]]; then
    echo "Neplatný název '$requested_name' pro '$role'. Povolené jsou písmena, čísla, _, . a -." >&2
    exit 2
  fi
  SELECTED_NAMES+=("$requested_name")

  if [[ "$MODE" == cloud ]]; then
    default_shards="$DEFAULT_NUM_SHARDS"
    if [[ "$role" == search ]]; then
      default_shards="$DEFAULT_SEARCH_NUM_SHARDS"
    fi
    if [[ "$INTERACTIVE" == 1 ]]; then
      read -r -p "Počet shardů pro '$requested_name' [$default_shards]: " requested_shards
      [[ -n "$requested_shards" ]] || requested_shards="$default_shards"
      read -r -p "Počet replik pro '$requested_name' [$DEFAULT_REPLICATION_FACTOR]: " requested_replicas
      [[ -n "$requested_replicas" ]] || requested_replicas="$DEFAULT_REPLICATION_FACTOR"
    else
      requested_shards="$default_shards"
      requested_replicas="$DEFAULT_REPLICATION_FACTOR"
    fi
    if [[ ! "$requested_shards" =~ ^[1-9][0-9]*$ ]]; then
      echo "Počet shardů pro '$requested_name' musí být kladné celé číslo." >&2
      exit 2
    fi
    if [[ ! "$requested_replicas" =~ ^[1-9][0-9]*$ ]]; then
      echo "Počet replik pro '$requested_name' musí být kladné celé číslo." >&2
      exit 2
    fi
    SELECTED_SHARDS+=("$requested_shards")
    SELECTED_REPLICAS+=("$requested_replicas")
  else
    SELECTED_SHARDS+=("")
    SELECTED_REPLICAS+=("")
  fi
  ((selected_count += 1))
done

if (( selected_count == 0 )); then
  echo "Není vybrán žádný core ani kolekce."
  exit 0
fi

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/kramerius-solr-setup.XXXXXX")"
trap 'rm -rf -- "$WORK_DIR"' EXIT
ARCHIVE="$WORK_DIR/installation.zip"
EXTRACT_DIR="$WORK_DIR/extracted"
mkdir -p "$EXTRACT_DIR"

echo "Stahuji instalační balíček v$INSTALLATION_VERSION: $DOWNLOAD_URL"
curl --fail --location --retry 3 --silent --show-error "$DOWNLOAD_URL" --output "$ARCHIVE"

python3 - "$ARCHIVE" "$EXTRACT_DIR" <<'PY'
import pathlib
import sys
import zipfile

archive = pathlib.Path(sys.argv[1])
target = pathlib.Path(sys.argv[2]).resolve()
with zipfile.ZipFile(archive) as bundle:
    for member in bundle.infolist():
        destination = (target / member.filename).resolve()
        if destination != target and target not in destination.parents:
            raise SystemExit(f"Unsafe path in installation.zip: {member.filename}")
    bundle.extractall(target)
PY

BUNDLE_PATH=""
if [[ -d "$EXTRACT_DIR/$BUNDLE_DIR" ]]; then
  BUNDLE_PATH="$EXTRACT_DIR/$BUNDLE_DIR"
else
  BUNDLE_PATH="$(find "$EXTRACT_DIR" -type d -name "$BUNDLE_DIR" -print -quit)"
fi
if [[ -z "$BUNDLE_PATH" ]]; then
  echo "V installation.zip chybí adresář $BUNDLE_DIR (typ $INSTALLATION_TYPE)." >&2
  exit 1
fi

# Validate every selected source before changing Solr, so a missing CDK
# reharvest directory cannot leave a partly prepared deployment.
for i in "${!ROLES[@]}"; do
  target_name="${SELECTED_NAMES[$i]}"
  [[ -n "$target_name" ]] || continue
  source_dir="$BUNDLE_PATH/${ROLES[$i]}"
  if [[ ! -d "$source_dir" || ! -f "$source_dir/solrconfig.xml" ]]; then
    echo "Konfigurace '${ROLES[$i]}' chybí nebo neobsahuje solrconfig.xml: $source_dir" >&2
    exit 1
  fi
  if [[ "$MODE" == single && ! -f "$source_dir/core.properties" ]]; then
    echo "Standalone konfigurace '${ROLES[$i]}' nemá core.properties: $source_dir" >&2
    exit 1
  fi
done

wait_for_solr() {
  local elapsed=0 timeout_seconds="$WAIT_TIMEOUT"
  echo "Čekám na Solr API $SOLR_URL (limit ${timeout_seconds}s)..."
  while (( elapsed <= timeout_seconds )); do
    if curl --fail --silent --show-error "$SOLR_URL/admin/info/system?wt=json" --output /dev/null 2>/dev/null; then
      return 0
    fi
    sleep 2
    ((elapsed += 2))
  done
  echo "Solr na $SOLR_URL v limitu ${timeout_seconds}s neodpověděl." >&2
  return 1
}

wait_for_solr

cloud_collections() {
  curl --fail --silent --show-error --get "$SOLR_URL/admin/collections" \
    --data-urlencode 'action=LIST' --data-urlencode 'wt=json' |
    python3 -c 'import json,sys; print("\n".join(json.load(sys.stdin).get("collections", [])))'
}

cloud_configsets() {
  curl --fail --silent --show-error --get "$SOLR_URL/admin/configs" \
    --data-urlencode 'action=LIST' --data-urlencode 'wt=json' |
    python3 -c 'import json,sys; print("\n".join(json.load(sys.stdin).get("configSets", [])))'
}

single_cores() {
  curl --fail --silent --show-error --get "$SOLR_URL/admin/cores" \
    --data-urlencode 'action=STATUS' --data-urlencode 'wt=json' |
    python3 -c 'import json,sys; print("\n".join(json.load(sys.stdin).get("status", {}).keys()))'
}

for i in "${!ROLES[@]}"; do
  role="${ROLES[$i]}"
  target_name="${SELECTED_NAMES[$i]}"
  [[ -n "$target_name" ]] || continue
  num_shards="${SELECTED_SHARDS[$i]}"
  replication_factor="${SELECTED_REPLICAS[$i]}"
  source_dir="$BUNDLE_PATH/$role"

  if [[ "$MODE" == single ]]; then
    existing_cores="$(single_cores)"
    if grep -Fqx -- "$target_name" <<<"$existing_cores"; then
      echo "Core '$target_name' už existuje; ponechávám ho beze změny."
      continue
    fi
    target_dir="$SINGLE_DATA_DIR/$target_name"
    if [[ -e "$target_dir" ]]; then
      echo "Cílový adresář už existuje, odmítám ho přepsat: $target_dir" >&2
      exit 1
    fi
    mkdir -p "$target_dir"
    cp -a "$source_dir/." "$target_dir/"
    if grep -q '^name=' "$target_dir/core.properties"; then
      sed -i "s/^name=.*/name=$target_name/" "$target_dir/core.properties"
    else
      printf '\nname=%s\n' "$target_name" >> "$target_dir/core.properties"
    fi
    curl --fail --silent --show-error --get "$SOLR_URL/admin/cores" \
      --data-urlencode 'action=CREATE' \
      --data-urlencode "name=$target_name" \
      --data-urlencode "instanceDir=$target_name" \
      --data-urlencode 'wt=json' >/dev/null
    echo "Vytvořen standalone core '$target_name' z konfigurace '$role'."
    continue
  fi

  existing_collections="$(cloud_collections)"
  if grep -Fqx -- "$target_name" <<<"$existing_collections"; then
    echo "Kolekce '$target_name' už existuje; ponechávám ji beze změny."
    continue
  fi

  existing_configsets="$(cloud_configsets)"
  if ! grep -Fqx -- "$target_name" <<<"$existing_configsets"; then
    config_zip="$WORK_DIR/$target_name.zip"
    python3 - "$source_dir" "$config_zip" <<'PY'
import pathlib
import sys
import zipfile

source = pathlib.Path(sys.argv[1])
archive = pathlib.Path(sys.argv[2])
with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as output:
    for path in sorted(source.rglob("*")):
        if path.is_file() and path.name != "core.properties":
            output.write(path, path.relative_to(source).as_posix())
PY
    curl --fail --silent --show-error --request POST \
      --header 'Content-Type: application/octet-stream' \
      --data-binary "@$config_zip" \
      "$SOLR_URL/admin/configs?action=UPLOAD&name=$target_name&wt=json" >/dev/null
    echo "Nahrán configset '$target_name' z konfigurace '$role'."
  else
    echo "Configset '$target_name' už existuje; ponechávám ho beze změny."
  fi

  curl --fail --silent --show-error --get "$SOLR_URL/admin/collections" \
    --data-urlencode 'action=CREATE' \
    --data-urlencode "name=$target_name" \
    --data-urlencode "collection.configName=$target_name" \
    --data-urlencode "numShards=$num_shards" \
    --data-urlencode "replicationFactor=$replication_factor" \
    --data-urlencode 'wt=json' >/dev/null
  echo "Vytvořena SolrCloud kolekce '$target_name' (shardy: $num_shards, repliky: $replication_factor) z configsetu '$target_name'."
done

echo "Příprava Solru dokončena."
