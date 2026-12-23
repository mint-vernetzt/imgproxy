#!/bin/sh
# Certbot entrypoint script for Let's Encrypt certificate generation

# Ensure environment variables are set
export ENABLE_TLS="${ENABLE_TLS:-false}"
export DOMAIN="${DOMAIN:-localhost}"
export EMAIL="${EMAIL:-}"

if [ "$ENABLE_TLS" = "true" ] && [ -n "$DOMAIN" ]; then
  echo "TLS is enabled. Starting certificate generation for domain: $DOMAIN"
  
  if [ -z "$EMAIL" ]; then
    echo "ERROR: ENABLE_TLS=true but EMAIL is not set. Cannot proceed."
    echo "Please set CERTBOT_EMAIL environment variable and restart."
    sleep infinity
  fi
  
  echo "Using email: $EMAIL"
  
  # Generate or renew certificate. "certbot renew" below does nothing without a first certificate, so retry until there is one.
  # 15 minutes stays below Let's Encrypt's limit for failed validations (5 per hour).
  until certbot certonly \
    --webroot \
    -w /var/www/certbot \
    -d "$DOMAIN" \
    --email "$EMAIL" \
    --agree-tos \
    --non-interactive \
    --keep-until-expiring
  do
    echo "Certificate request failed. Retrying in ${RETRY_INTERVAL:-15m}..." >&2
    sleep "${RETRY_INTERVAL:-15m}"
  done

  echo "Certificate request finished. Nginx will reload automatically when a certificate is available."
  
  # Renewal loop
  echo "Starting renewal loop (checking every 12 hours)..."
  while true; do
    sleep 12h
    echo "Running certbot renew..."
    certbot renew --quiet
    echo "Renewal check finished. Nginx will reload automatically if the certificate changed."
  done
else
  echo "TLS is disabled. Skipping certificate generation."
  sleep infinity
fi
