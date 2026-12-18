# Build environment for mkxp-z on ArkOS handhelds.
#
# Ubuntu 20.04 is deliberate: its cross toolchains link against glibc 2.31,
# old enough for the console's own glibc. A newer toolchain produces binaries
# that fail on the device with "GLIBC_2.3x not found", and bundling a newer
# glibc breaks dlopen() of the console's GPU drivers.

FROM ubuntu:20.04@sha256:8feb4d8ca5354def3d8fce243717141ce31e2c428701f6682bd2fafe15388214 AS base
ENV DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential ca-certificates curl git xz-utils \
    && rm -rf /var/lib/apt/lists/*

# Cross-compiling Ruby needs a host Ruby of the same version (BASERUBY).
FROM base AS baseruby
ARG RUBY_URL=https://cache.ruby-lang.org/pub/ruby/3.1/ruby-3.1.3.tar.gz
ARG RUBY_SHA256=5ea498a35f4cd15875200a52dde42b6eb179e1264e17d78732c3a57cd1c6ab9e
RUN apt-get update && apt-get install -y --no-install-recommends \
        autoconf bison libffi-dev libyaml-dev zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL -o /tmp/ruby.tar.gz "$RUBY_URL" \
    && echo "$RUBY_SHA256  /tmp/ruby.tar.gz" | sha256sum -c - \
    && mkdir /tmp/ruby && tar -xzf /tmp/ruby.tar.gz -C /tmp/ruby --strip-components=1 \
    && cd /tmp/ruby \
    && ./configure --prefix=/opt/baseruby --disable-install-doc \
    && make -j"$(nproc)" && make install \
    && rm -rf /tmp/ruby /tmp/ruby.tar.gz

FROM base
# No host -dev packages of libraries we cross-build (zlib, png, ...): Ubuntu's
# cross compilers also search /usr/include, so their headers would leak in.
RUN apt-get update && apt-get install -y --no-install-recommends \
        gcc-arm-linux-gnueabihf g++-arm-linux-gnueabihf \
        autoconf automake bison file gperf libtool libtool-bin \
        ninja-build pkg-config python3 python3-pip shellcheck vim-common zip \
        libffi7 libyaml-0-2 \
    && rm -rf /var/lib/apt/lists/*
RUN pip3 install --no-cache-dir meson==1.3.2 cmake==3.28.3
COPY --from=baseruby /opt/baseruby /opt/baseruby
ENV PATH=/opt/baseruby/bin:$PATH
RUN ruby --version && meson --version && cmake --version | head -1 \
    && arm-linux-gnueabihf-gcc --version | head -1 \
    && dpkg-query -W -f='${Package} ${Version}\n' > /etc/toolchain-versions.txt
WORKDIR /work
