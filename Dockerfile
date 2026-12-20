# Two images from one file (compose.yaml builds both):
#
#   ciq       Ubuntu 22.04: Garmin's SDK Manager and the monkeyc compiler.
#   ciq-test  Ubuntu 24.04: the SDK 9 simulator, for scripts/ciq-test.
#
# They cannot be one image. The SDK Manager links against WebKitGTK 4.0,
# which only Ubuntu 22.04 still ships; the SDK 9 simulator needs glibc 2.38
# and WebKitGTK 4.1, which 22.04 does not have (it has glibc 2.35). Both
# images use the same SDK and device files through the ciq-sdk volume.

# ---- ciq-test: build + unit tests in the simulator, headless ---------------
FROM ubuntu:24.04 AS ciq-test

ARG DEBIAN_FRONTEND=noninteractive
ARG UID=1000
ARG GID=1000

RUN apt-get update \
    && apt-get install --yes --no-install-recommends \
        ca-certificates \
        fonts-dejavu-core \
        libjavascriptcoregtk-4.1-0 \
        libjpeg-turbo8 \
        libsecret-1-0 \
        libsm6 \
        libsoup-3.0-0 \
        libusb-1.0-0 \
        libwebkit2gtk-4.1-0 \
        libx11-6 \
        libxext6 \
        libxkbcommon0 \
        libxxf86vm1 \
        openjdk-17-jre-headless \
        openssl \
        python3 \
        xvfb \
    && rm -rf /var/lib/apt/lists/*

# The 24.04 image ships a user "ubuntu" with UID/GID 1000; replace it.
RUN (userdel --remove ubuntu 2>/dev/null || true) \
    && (groupdel ubuntu 2>/dev/null || true) \
    && groupadd --gid "${GID}" ciq \
    && useradd --uid "${UID}" --gid "${GID}" --create-home --shell /bin/bash ciq \
    && mkdir --parents /workspace \
    && chown ciq:ciq /workspace

COPY docker/ciq-entrypoint.sh /usr/local/bin/ciq-entrypoint
RUN chmod +x /usr/local/bin/ciq-entrypoint

WORKDIR /workspace
ENV HOME=/home/ciq
ENV XDG_CONFIG_HOME=/home/ciq/.config
ENV XDG_CACHE_HOME=/home/ciq/.cache
ENTRYPOINT ["/usr/local/bin/ciq-entrypoint"]
CMD ["scripts/ciq-test"]

# ---- ciq: SDK Manager + builds (the default target) ------------------------
FROM ubuntu:22.04 AS ciq

ARG DEBIAN_FRONTEND=noninteractive
ARG UID=1000
ARG GID=1000

# Ubuntu 22.04 (Jammy) is deliberately used because Garmin's SDK Manager
# dynamically links against WebKitGTK 4.0 and JavaScriptCoreGTK 4.0, which
# newer Ubuntu/Debian releases no longer provide.
RUN apt-get update \
    && apt-get install --yes --no-install-recommends \
        ca-certificates \
        dbus-x11 \
        file \
        libcurl4 \
        libjavascriptcoregtk-4.0-18 \
        libjpeg-turbo8 \
        libsecret-1-0 \
        libusb-1.0-0 \
        libwebkit2gtk-4.0-37 \
        libx11-6 \
        libxext6 \
        libxxf86vm1 \
        openjdk-17-jre-headless \
        openssl \
        xvfb \
    && rm -rf /var/lib/apt/lists/*

RUN groupadd --gid "${GID}" ciq \
    && useradd --uid "${UID}" --gid "${GID}" --create-home --shell /bin/bash ciq \
    && mkdir --parents /workspace \
    && chown ciq:ciq /workspace

COPY docker/ciq-entrypoint.sh /usr/local/bin/ciq-entrypoint
RUN chmod +x /usr/local/bin/ciq-entrypoint

WORKDIR /workspace
ENV HOME=/home/ciq
ENV XDG_CONFIG_HOME=/home/ciq/.config
ENV XDG_CACHE_HOME=/home/ciq/.cache
ENTRYPOINT ["/usr/local/bin/ciq-entrypoint"]
CMD ["bash"]
