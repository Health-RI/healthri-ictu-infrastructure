#!/usr/bin/env bash
# Add, update, read and delete catalogue metadata in a Piveau hub-repo through its API.
#
# Usage: scripts/metadata.sh <command> [arguments]   (scripts/metadata.sh help for the list)
#
# Environment:
#   HUB_REPO_URL      address of hub-repo (default http://localhost:9080, the port docker-compose.yml publishes)
#   HUB_REPO_API_KEY  the API key hub-repo is configured with (PIVEAU_HUB_API_KEY); needed to write or delete
#
# See docs/metadata.md for the full procedure.
set -euo pipefail

HUB_REPO_URL="${HUB_REPO_URL:-http://localhost:9080}"
HUB_REPO_URL="${HUB_REPO_URL%/}"

usage() {
  cat <<'EOF'
Usage: scripts/metadata.sh <command> [arguments]

Catalogues:
  catalogue list                                   list the catalogue ids
  catalogue get    <catalogue-id>                  print a catalogue as Turtle
  catalogue put    <catalogue-id> <file>           create the catalogue, or replace it if it exists
  catalogue delete <catalogue-id> [--yes]          delete the catalogue AND all its datasets

Datasets (addressed by the catalogue and an id of your choice: lowercase letters, digits, '-', '~'):
  dataset list   <catalogue-id>                    list the original ids of the catalogue's datasets
  dataset get    <catalogue-id> <dataset-id>       print a dataset as Turtle
  dataset put    <catalogue-id> <dataset-id> <file>  create the dataset, or replace it if it exists
  dataset delete <catalogue-id> <dataset-id> [--yes] delete the dataset and its distributions

<file> is RDF; its format is taken from the extension:
  .ttl  .rdf/.xml/.owl  .jsonld/.json  .nt  .nq  .n3  .trig

Environment:
  HUB_REPO_URL      hub-repo address (default http://localhost:9080)
  HUB_REPO_API_KEY  hub-repo API key, required for put and delete
EOF
}

die() { echo "error: $*" >&2; exit 1; }

content_type() {
  case "${1,,}" in
    *.ttl) echo "text/turtle" ;;
    *.rdf | *.xml | *.owl) echo "application/rdf+xml" ;;
    *.jsonld | *.json) echo "application/ld+json" ;;
    *.nt) echo "application/n-triples" ;;
    *.nq) echo "application/n-quads" ;;
    *.n3) echo "text/n3" ;;
    *.trig) echo "application/trig" ;;
    *) die "cannot tell the RDF format of '$1' from its extension (use .ttl, .rdf, .jsonld, .nt, .nq, .n3 or .trig)" ;;
  esac
}

# Catalogue ids must match hub-repo's pattern; checking here gives a clear message instead of a 400.
check_catalogue_id() {
  [[ "$1" =~ ^[a-z0-9-]+$ ]] || die "catalogue id '$1' may only hold lowercase letters, digits and '-'"
}

# Dataset ids too: creating a dataset goes through PUT /datasets/{id}, whose id has hub-repo's pattern.
check_dataset_id() {
  [[ "$1" =~ ^[a-z0-9~-]+$ ]] || die "dataset id '$1' may only hold lowercase letters, digits, '-' and '~'"
}

need_key() {
  [[ -n "${HUB_REPO_API_KEY:-}" ]] || die "set HUB_REPO_API_KEY to the hub-repo API key to write or delete"
}

confirm() {
  local what="$1" flag="${2:-}"
  [[ "$flag" == "--yes" ]] && return 0
  [[ -t 0 ]] || die "refusing to delete $what without --yes when not run interactively"
  local answer
  read -r -p "Delete $what from $HUB_REPO_URL? This cannot be undone. [y/N] " answer
  [[ "$answer" == [yY] || "$answer" == [yY][eE][sS] ]] || die "not deleted"
}

# request <method> <path+query> [curl arguments...]
# Prints the response body; fails with the HTTP status and body on anything but 2xx/304.
request() {
  local method="$1" path="$2"
  shift 2
  local body status
  body=$(mktemp)
  local args=(-sS -X "$method" -o "$body" -w '%{http_code}')
  [[ -n "${HUB_REPO_API_KEY:-}" ]] && args+=(-H "X-API-Key: $HUB_REPO_API_KEY")
  if ! status=$(curl "${args[@]}" "$@" "$HUB_REPO_URL$path"); then
    rm -f "$body"
    die "could not reach hub-repo at $HUB_REPO_URL"
  fi
  local rc=0
  case "$status" in
    2?? | 304)
      cat "$body"
      [[ -s "$body" && "$(tail -c1 "$body")" != "" ]] && echo
      echo "$method $path: HTTP $status" >&2
      ;;
    *)
      echo "$method $path: HTTP $status" >&2
      cat "$body" >&2
      echo >&2
      case "$status" in
        401 | 403) echo "hint: check HUB_REPO_API_KEY" >&2 ;;
        404) echo "hint: check the ids; a dataset needs its catalogue to exist first" >&2 ;;
        400) echo "hint: hub-repo rejected the payload; the body above says why (often a validation report)" >&2 ;;
      esac
      rc=1
      ;;
  esac
  rm -f "$body"
  return "$rc"
}

put_file() {
  local path="$1" file="$2"
  [[ -f "$file" ]] || die "no such file: $file"
  need_key
  request PUT "$path" -H "Content-Type: $(content_type "$file")" --data-binary "@$file"
}

# put_dataset <catalogue-id> <dataset-id> <file>
# PUT /catalogues/{c}/datasets/origin is documented as create-or-update, but the hub-repo image in
# docker-compose.yml (sha-3169de4) answers 404 "Dataset not found" for a dataset that does not exist
# yet. So update through that route, and create through PUT /datasets/{id}?catalogue={c} (deprecated,
# but it creates the dataset under the same original id).
put_dataset() {
  local catalogue="$1" id="$2" file="$3" exists
  [[ -f "$file" ]] || die "no such file: $file"
  need_key
  exists=$(curl -sS -o /dev/null -w '%{http_code}' \
    "$HUB_REPO_URL/catalogues/$catalogue/datasets/origin?originalId=$id") ||
    die "could not reach hub-repo at $HUB_REPO_URL"
  case "$exists" in
    200) put_file "/catalogues/$catalogue/datasets/origin?originalId=$id" "$file" ;;
    404) put_file "/datasets/$id?catalogue=$catalogue" "$file" ;;
    *) die "could not tell whether dataset '$id' exists: GET answered HTTP $exists" ;;
  esac
}

main() {
  local kind="${1:-help}" cmd="${2:-}"
  case "$kind $cmd" in
    "catalogue list")
      request GET "/catalogues?valueType=identifiers&limit=5000" -H "Accept: application/json"
      ;;
    "catalogue get")
      [[ $# -eq 3 ]] || die "usage: catalogue get <catalogue-id>"
      check_catalogue_id "$3"
      request GET "/catalogues/$3" -H "Accept: text/turtle"
      ;;
    "catalogue put")
      [[ $# -eq 4 ]] || die "usage: catalogue put <catalogue-id> <file>"
      check_catalogue_id "$3"
      put_file "/catalogues/$3" "$4"
      ;;
    "catalogue delete")
      [[ $# -eq 3 || $# -eq 4 ]] || die "usage: catalogue delete <catalogue-id> [--yes]"
      check_catalogue_id "$3"
      need_key
      confirm "catalogue '$3' and ALL its datasets" "${4:-}"
      request DELETE "/catalogues/$3"
      ;;
    "dataset list")
      [[ $# -eq 3 ]] || die "usage: dataset list <catalogue-id>"
      check_catalogue_id "$3"
      request GET "/catalogues/$3/datasets?valueType=originalIds&limit=5000" -H "Accept: application/json"
      ;;
    "dataset get")
      [[ $# -eq 4 ]] || die "usage: dataset get <catalogue-id> <dataset-id>"
      check_catalogue_id "$3"
      check_dataset_id "$4"
      request GET "/catalogues/$3/datasets/origin?originalId=$4" -H "Accept: text/turtle"
      ;;
    "dataset put")
      [[ $# -eq 5 ]] || die "usage: dataset put <catalogue-id> <dataset-id> <file>"
      check_catalogue_id "$3"
      check_dataset_id "$4"
      put_dataset "$3" "$4" "$5"
      ;;
    "dataset delete")
      [[ $# -eq 4 || $# -eq 5 ]] || die "usage: dataset delete <catalogue-id> <dataset-id> [--yes]"
      check_catalogue_id "$3"
      check_dataset_id "$4"
      need_key
      confirm "dataset '$4' of catalogue '$3'" "${5:-}"
      request DELETE "/catalogues/$3/datasets/origin?originalId=$4"
      ;;
    "help "* | "-h "* | "--help "*)
      usage
      ;;
    *)
      usage >&2
      exit 2
      ;;
  esac
}

main "$@"
