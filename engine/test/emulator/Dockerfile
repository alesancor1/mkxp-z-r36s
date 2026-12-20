# The emulator (README.md here), built by make tools: runs the console's armhf
# engine under qemu-user, drawing with Mesa's software renderer (llvmpipe)
# through SDL's offscreen EGL driver.
FROM ubuntu:22.04@sha256:f8094bc50f643efc04935a4bc01e4050c7e117cfaefc6653c8215aa876f7762f
ENV DEBIAN_FRONTEND=noninteractive
RUN dpkg --add-architecture armhf \
 && sed -i 's/^deb http/deb [arch=amd64] http/' /etc/apt/sources.list \
 && for suite in jammy jammy-updates; do \
        echo "deb [arch=armhf] http://ports.ubuntu.com/ubuntu-ports $suite main universe" >> /etc/apt/sources.list; \
    done \
 && apt-get update \
 && apt-get install -y --no-install-recommends qemu-user unzip \
        libc6:armhf libstdc++6:armhf libgcc-s1:armhf zlib1g:armhf \
        libegl1:armhf libegl-mesa0:armhf libgles2:armhf libgl1-mesa-dri:armhf libgbm1:armhf \
 && rm -rf /var/lib/apt/lists/*
