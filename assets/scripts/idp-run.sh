#!/usr/bin/env bash
# Send a file to the published IDP document action.
# A PDF is split into pages, each page is sent to IDP, and consecutive pages with
# the same sales order number are saved together as one PDF in assets/output/.
# Usage: assets/scripts/idp-run.sh "assets/samples/Internal Docs.pdf"
set -euo pipefail

BASE="https://idp-rt.eu-central-1.eu1.anypoint.mulesoft.com/api/v1/organizations/e4352f2d-9759-4055-930e-8a13244d0f45/actions/b80ef250-50bb-4e55-88e1-4eabc9596c67/versions/1.0.0/executions"
TOKEN_URL="https://eu1.anypoint.mulesoft.com/accounts/api/v2/oauth2/token"
ENV_FILE="$(dirname "$0")/../../.env"

file="${1:?Usage: $0 <file>}"
[[ -f $file ]] || { echo "File not found: $file" >&2; exit 1; }

# Credentials: environment variables first, then .env, then ask.
env_value() {
  [[ -f $ENV_FILE ]] || return 0
  sed -nE "s/^[[:space:]]*(export[[:space:]]+)?$1[[:space:]]*[=:][[:space:]]*//p" "$ENV_FILE" |
    head -n1 | sed -E "s/[[:space:]]*\r?$//; s/^\"(.*)\"$/\1/; s/^'(.*)'$/\1/"
}
CLIENT_ID="${CLIENT_ID:-$(env_value CLIENT_ID)}"
CLIENT_SECRET="${CLIENT_SECRET:-$(env_value CLIENT_SECRET)}"
[[ -n $CLIENT_ID ]] || read -rp "Client ID: " CLIENT_ID
[[ -n $CLIENT_SECRET ]] || { read -rsp "Client secret: " CLIENT_SECRET; echo; }

# call <curl args...> : prints the body, stops on an HTTP error
call() {
  local out code
  out=$(curl -sS -w '\n%{http_code}' "$@")
  code=${out##*$'\n'}
  out=${out%$'\n'*}
  if (( code >= 300 )); then
    echo "HTTP $code: $out" >&2
    return 1
  fi
  printf '%s' "$out"
}

echo "Getting token..." >&2
response=$(CID="$CLIENT_ID" CS="$CLIENT_SECRET" jq -n \
  '{grant_type: "client_credentials", client_id: env.CID, client_secret: env.CS}' |
  call -X POST "$TOKEN_URL" -H 'Content-Type: application/json' --data @-)
token=$(jq -r '.access_token' <<<"$response")

# process <file> : uploads it, waits, and leaves the final response in $result
process() {
  local f=$1 type response id status
  # The declared type has to match the file
  case ${f,,} in
    *.pdf) type=application/pdf ;;
    *.png) type=image/png ;;
    *.jpg | *.jpeg) type=image/jpeg ;;
    *.tif | *.tiff) type=image/tiff ;;
    *) echo "Unsupported file type: $f" >&2; return 1 ;;
  esac

  echo "Uploading $f ($type)..." >&2
  response=$(call -X POST "$BASE" \
    -H @<(printf 'Authorization: Bearer %s' "$token") \
    -F "file=@\"$f\";type=$type")
  echo "--- POST response ---"
  jq . <<<"$response"
  id=$(jq -r '.id // empty' <<<"$response")
  [[ -n $id ]] || { echo "No execution ID in response: $response" >&2; return 1; }

  # Poll every 5 seconds, for up to 10 minutes
  for _ in $(seq 120); do
    result=$(call "$BASE/$id" -H @<(printf 'Authorization: Bearer %s' "$token"))
    status=$(jq -r '.status' <<<"$result")
    echo "Status: $status" >&2
    case $status in
      ACKNOWLEDGED | IN_PROGRESS | RESULTS_PENDING) sleep 5 ;;
      *)
        echo "--- GET response ---"
        jq . <<<"$result"
        return 0
        ;;
    esac
  done
  echo "Timed out. Execution ID: $id" >&2
  return 1
}

# Images are sent as they are
if [[ ${file,,} != *.pdf ]]; then
  process "$file"
  exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
pdfseparate "$file" "$work/page-%d.pdf"
total=$(find "$work" -name 'page-*.pdf' | wc -l)
echo "Split into $total pages" >&2

# Ask IDP for the sales order number of each page
orders=()
for ((n = 1; n <= total; n++)); do
  echo "=== Page $n of $total ===" >&2
  process "$work/page-$n.pdf"
  so=$(jq -r '.pages[0].prompts.SalesOrder.answer.value // ""' <<<"$result" |
    grep -oE 'SOR[0-9]{8}' | head -n1 || true)
  orders[n]=${so:-UNKNOWN}
done

# Group consecutive pages with the same number. Unread pages stay on their own.
name=$(basename "$file")
out="$(dirname "$0")/../output/${name%.*}-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$out"
echo
echo "=== Documents ==="
first=1
count=0
for ((n = 1; n <= total; n++)); do
  so=${orders[n]}
  if ((n < total)) && [[ $so != UNKNOWN && ${orders[n + 1]} == "$so" ]]; then
    continue
  fi
  pages=()
  for ((i = first; i <= n; i++)); do pages+=("$work/page-$i.pdf"); done
  target="$out/${so}_p${first}-${n}.pdf"
  if ((${#pages[@]} == 1)); then
    cp "${pages[0]}" "$target"
  else
    pdfunite "${pages[@]}" "$target"
  fi
  echo "$so  pages $first-$n"
  count=$((count + 1))
  first=$((n + 1))
done
echo "$count documents saved in $out"
