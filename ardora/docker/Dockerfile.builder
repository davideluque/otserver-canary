# Tools to build the server and its tests. No source and no secrets inside.
FROM ubuntu:24.04
ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      git cmake ninja-build build-essential gcc-14 g++-14 autoconf automake libtool \
      ca-certificates curl zip unzip tar pkg-config python3 linux-libc-dev \
    && update-alternatives --install /usr/bin/gcc gcc /usr/bin/gcc-14 100 \
         --slave /usr/bin/g++ g++ /usr/bin/g++-14 \
    && rm -rf /var/lib/apt/lists/*
ENV CC=gcc-14 CXX=g++-14 VCPKG_FORCE_SYSTEM_BINARIES=1
WORKDIR /build
