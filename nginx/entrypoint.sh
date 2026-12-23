#!/bin/sh
# Select nginx configuration based on environment

# Ensure environment variables are exported for envsubst
export DOMAIN="${DOMAIN:-localhost}"
export ENABLE_TLS="${ENABLE_TLS:-false}"
CERT_PATH="/etc/letsencrypt/live/${DOMAIN}/fullchain.pem"
KEY_PATH="/etc/letsencrypt/live/${DOMAIN}/privkey.pem"

# additional envsubst vars
export CACHE_KEYS_ZONE_SIZE="${CACHE_KEYS_ZONE_SIZE:-100m}"
export CACHE_MAX_SIZE="${CACHE_MAX_SIZE:-1g}"
export CACHE_INACTIVE="${CACHE_INACTIVE:-24h}"

TEMPLATE_VARS='${DOMAIN} ${CACHE_KEYS_ZONE_SIZE} ${CACHE_MAX_SIZE} ${CACHE_INACTIVE}'

render() {
  envsubst "$TEMPLATE_VARS" < "/etc/nginx/templates/$1"
}

certificate_signature() {
  [ -f "$CERT_PATH" ] && [ -f "$KEY_PATH" ] &&
    sha256sum "$CERT_PATH" "$KEY_PATH" 2>/dev/null
}

watch_certificate() {
  loaded_signature="$1"
  while true; do
    sleep "${CERT_CHECK_INTERVAL:-10}"
    if ! current_signature="$(certificate_signature)" || [ "$current_signature" = "$loaded_signature" ]; then
      continue
    fi

    candidate="$(mktemp /etc/nginx/conf.d/.cert-config.XXXXXX)" || continue
    backup="$(mktemp /etc/nginx/conf.d/.cert-backup.XXXXXX)" || {
      rm -f "$candidate"
      continue
    }

    if render prod.conf > "$candidate" &&
       cp /etc/nginx/conf.d/default.conf "$backup" &&
       mv "$candidate" /etc/nginx/conf.d/default.conf; then
      if nginx -t && nginx -s reload; then
        loaded_signature="$current_signature"
        echo "Certificate loaded; nginx configuration reloaded."
      else
        echo "Certificate reload failed; restoring previous nginx configuration." >&2
        mv "$backup" /etc/nginx/conf.d/default.conf
      fi
    else
      echo "Could not prepare nginx certificate configuration; will retry." >&2
    fi
    rm -f "$candidate" "$backup"
  done
}

if [ "$ENABLE_TLS" = "true" ]; then
  if initial_signature="$(certificate_signature)"; then
    echo "Certificate found at $CERT_PATH. Loading production configuration (TLS enabled)"
    render prod.conf > /etc/nginx/conf.d/default.conf
  else
    initial_signature=""
    echo "TLS enabled but certificate not found yet. Starting HTTP-only for ACME challenges..."
    render acme.conf > /etc/nginx/conf.d/default.conf
  fi
  watch_certificate "$initial_signature" &
else
  echo "Loading development configuration (TLS disabled)"
  render dev.conf > /etc/nginx/conf.d/default.conf
fi

# Start nginx
exec nginx -g 'daemon off;'
