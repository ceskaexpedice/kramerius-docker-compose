FROM eclipse-temurin:21.0.5_11-jre-noble

ARG MAJOR_KEYCLOAK_VERSION=22.0.11
ARG MINOR_KEYCLOAK_VERSION=1.10
ARG LATEST_KEYCLOAK_URL=https://github.com/eosc-kc/keycloak/releases/download/${MAJOR_KEYCLOAK_VERSION}-${MINOR_KEYCLOAK_VERSION}/keycloak.tar.gz
ARG MAX_REDIRECTS=10

COPY eduid.sh /opt/keycloak-${MAJOR_KEYCLOAK_VERSION}/bin/eduid.sh
RUN chown 1001:1001 /opt/keycloak-${MAJOR_KEYCLOAK_VERSION}/bin/eduid.sh
RUN chmod +x /opt/keycloak-${MAJOR_KEYCLOAK_VERSION}/bin/eduid.sh

RUN apt-get update; \
    mkdir /opt/keycloak-tmp; \
    wget -t 10 --max-redirect "$MAX_REDIRECTS" --retry-connrefused -nv \
      "$LATEST_KEYCLOAK_URL" -O /opt/keycloak-tmp/keycloak.tar.gz; \
    tar xzf /opt/keycloak-tmp/keycloak.tar.gz -C /opt/; \
    ln -s "/opt/keycloak-${MAJOR_KEYCLOAK_VERSION}" /opt/keycloak

ENTRYPOINT ["/opt/keycloak/bin/eduid.sh", "--verbose", "start-dev"]
