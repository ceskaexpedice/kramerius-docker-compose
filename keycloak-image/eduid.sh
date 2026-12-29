#!/usr/bin/env bash
echo "EDUID script is running"
set -e

echo "/opt/keycloak/bin/kc.sh build"
/opt/keycloak/bin/kc.sh build

if [ -n "$1" ]; then
  echo "/opt/keycloak/bin/kc.sh $@"
  exec /opt/keycloak/bin/kc.sh "$@"
else
  exec /opt/keycloak/bin/kc.sh --verbose start-dev --db=postgres --db-url=jdbc:postgresql://keycloakPostgres:5432/keycloak --db-username=keycloak --db-password=keycloak
fi
