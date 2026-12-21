# shellcheck shell=bash
# Usage: ghostfolio_mcp HOST SCOPES
# Signs in with the security token of the Ghostfolio user, makes or renews the access of the type MCP of this agent
# host with SCOPES (a JSON array), and serves /mcp with the ID of that access as the bearer. The secrets go to curl on
# stdin and file descriptors.

ghostfolio_mcp() {
  local host=$1 scopes=$2 jwt='' alias="mcp-$HOMELAB_MCP_USER" expires accesses id
  if [[ -z ${GHOSTFOLIO_TOKEN:-} ]]; then
    echo "Ghostfolio MCP: no GHOSTFOLIO_TOKEN: it is the security token of the Ghostfolio user, set it with sudo setup-secrets on a host that has no setup-secrets source of that name, or fix that source" >&2
    exit 1
  fi
  jwt=$(jq -n '{accessToken: env.GHOSTFOLIO_TOKEN}' |
    ghostfolio_api 'Signing in with the security token' POST /api/v1/auth/anonymous | jq -r '.authToken // empty')
  ghostfolio_require "$jwt" 'Signing in with the security token'

  expires=$(date -u -d '+1 year' +%FT%TZ)
  accesses=$(ghostfolio_api 'Listing the accesses' GET /api/v1/accesses)
  id=$(jq -r --arg alias "$alias" \
    'first(.accesses[] | select(.type == "MCP" and .alias == $alias) | .id) // empty' <<<"$accesses")
  if [[ -z $id ]]; then
    id=$(jq -n --arg alias "$alias" --arg expiresAt "$expires" --argjson scopes "$scopes" \
      '{$alias, $expiresAt, $scopes, type: "MCP"}' | ghostfolio_api "Creating the access $alias" POST /api/v1/accesses | jq -r '.id // empty')
    ghostfolio_require "$id" "Creating the access $alias"
  else
    jq -n --arg id "$id" --arg alias "$alias" --arg expiresAt "$expires" --argjson scopes "$scopes" \
      '{$id, $alias, $expiresAt, $scopes}' |
      ghostfolio_api "Renewing the access $alias" PUT "/api/v1/accesses/$id" >/dev/null
  fi

  exec mcp-proxy --transport streamablehttp -H Host "$host" -H Authorization "Bearer $id" "$HOMELAB_MCP_URL/mcp"
}

# Usage: ghostfolio_api STEP METHOD PATH
# The body of the request on stdin unless METHOD is GET, the body of the response on stdout
ghostfolio_api() {
  local step=$1 method=$2 path=$3 data=() out status rc=0
  [[ $method = GET ]] || data=(--data-binary @-)
  out=$(curl -s -X "$method" -H @<(ghostfolio_headers) "${data[@]}" -w '\n%{http_code}' "$HOMELAB_MCP_URL$path") || rc=$?
  if ((rc)); then
    echo "Ghostfolio MCP: $step failed: no response (curl exit $rc)" >&2
    return 1
  fi
  status=${out##*$'\n'}
  if [[ $status != 2?? ]]; then
    echo "Ghostfolio MCP: $step failed: HTTP $status" >&2
    return 1
  fi
  printf '%s\n' "${out%$'\n'*}"
}

ghostfolio_headers() {
  printf 'Host: %s\nContent-Type: application/json\n' "$host"
  [[ -z $jwt ]] || printf 'Authorization: Bearer %s\n' "$jwt"
}

ghostfolio_require() {
  if [[ -z $1 ]]; then
    echo "Ghostfolio MCP: $2 failed: no ID or token in the response" >&2
    exit 1
  fi
}
