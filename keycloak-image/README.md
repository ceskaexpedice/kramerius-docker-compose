# Reconstructed EOSC-KC Keycloak image

This directory reconstructs `ceskaexpedice/keycloak_eduid:22.0.11-1.10` from the image history and the `eduid.sh` file extracted from that image.

Build it from this directory with:

```bash
docker build -t ceskaexpedice/keycloak_eduid:22.0.11-1.10 .
```

The recipe downloads the EOSC-KC release archive and uses `eclipse-temurin:21.0.5_11-jre-noble` as its base. The base tag is inferred from matching image layers; the original build's base-image digest and original Dockerfile were not embedded in the image, so this is a source-equivalent reconstruction rather than a byte-for-byte reproduction.

The `eduid.sh` script runs `kc.sh build` every time the container starts, then passes its arguments to `kc.sh`. The default image entrypoint starts development mode; the Compose deployment overrides it with production `start` arguments.
