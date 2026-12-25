# syntax=docker/dockerfile:1

# Nothing is built from source but heimdall itself: `gyllir` is downloaded as a prebuilt release
# asset, and it downloads the brokkr release (bundling midgard) that `[compiler]` in gyllir.toml
# pins. The build-args have no default on purpose - YMIR_VERSION at the repo root is the single
# source of truth, and every CI workflow computes them from it. To build locally:
#   . ./YMIR_VERSION
#   docker build --build-arg GYLLIR_VERSION="$GYLLIR_VERSION" --build-arg LLVM_VERSION="$LLVM_VERSION" \
#     --target test .
ARG GYLLIR_VERSION
ARG LLVM_VERSION

FROM ubuntu:26.04 AS toolchain
ARG GYLLIR_VERSION
ARG LLVM_VERSION
ENV DEBIAN_FRONTEND=noninteractive

RUN test -n "$GYLLIR_VERSION" && test -n "$LLVM_VERSION" || \
    (echo "GYLLIR_VERSION and LLVM_VERSION build-args are required - see YMIR_VERSION" >&2 && exit 1)

# What the brokkr .deb depends on (gyllir unpacks it without installing its dependencies), and
# what gyllir needs to fetch it (curl, dpkg-deb).
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates curl git build-essential \
        libgc-dev libdwarf-dev libssl-dev libgmp10 libmpfr6 "libllvm${LLVM_VERSION}" \
    && rm -rf /var/lib/apt/lists/*

RUN curl -fsSL -o /tmp/gyllir.deb \
        "https://github.com/GNU-Ymir/Gyllir/releases/download/${GYLLIR_VERSION}/gyllir_${GYLLIR_VERSION}_amd64.deb" \
    && apt-get update \
    && apt-get install -y --no-install-recommends /tmp/gyllir.deb \
    && rm -f /tmp/gyllir.deb \
    && rm -rf /var/lib/apt/lists/*

RUN gyllir --version

# Compiles libheimdall.a and, with `test --dry`, ./heimdall.test without running it - the `test`
# stage below (and the CI workflow) run it. The log is kept in the image so CI can read the
# warnings back even when this layer comes from the cache.
FROM toolchain AS build
WORKDIR /heimdall
COPY . .
RUN bash -o pipefail -c 'gyllir test --dry 2>&1 | tee build.log'

FROM build AS test
RUN ./heimdall.test -sf -j "$(nproc)"
