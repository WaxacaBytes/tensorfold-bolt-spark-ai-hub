# TensorFold's Zig engine with the libbolt backend for Nemotron 3.5 Bolt, for the Spark AI Hub
# (DGX Spark: aarch64, GB10 sm_121)
#
# Mia's AI Lab's single-Spark recipe builds this engine with scripts/prepare.sh. Their last published
# image (zig-46a08c1-5e11cf1ed295) is TensorFold 1.0.12; their repo has since moved to TensorFold v1.1.6
# with the lazy Mamba-state path and its fix, and publishes no image of that. This repo builds exactly
# their prepare.sh Dockerfile at their commit 6b064a3 (2026-11-01), once, in CI:
#   https://github.com/MiaAI-Lab/Nemotron-3.5-Bolt-TensorFold-DGX-Spark
#
# The only changes from their Dockerfile: the base image is pinned by digest, and their patches/ and
# engine/ folders are fetched from their repo at the pinned commit instead of copied from a checkout.
# The tag zig-eea9dc9-4425be0c2259 is the one their scripts/config.sh computes for this build.
#
# No weights here: the Spark AI Hub recipe mounts its checkpoint from the Repos store.

ARG BASE_IMAGE=nvcr.io/nvidia/pytorch:26.07-py3@sha256:2140e699b3beaf7f96a0081fd9c9406bc3832b435cdb60dfa2d261f7d2f34a1c
FROM ${BASE_IMAGE} AS build
ARG ZIG_VERSION=0.17.0
ARG ZIG_SHA256=9e8d11661d4ae3bd57702a3832781e23ad151dde5798e16a5ccd503f65234ff8
RUN curl -fsSL -o /tmp/zig.tar.xz "https://ziglang.org/download/${ZIG_VERSION}/zig-aarch64-linux-${ZIG_VERSION}.tar.xz" && \
    echo "${ZIG_SHA256}  /tmp/zig.tar.xz" | sha256sum -c - && \
    mkdir -p /opt/zig && tar -xJf /tmp/zig.tar.xz -C /opt/zig --strip-components=1 && rm /tmp/zig.tar.xz && \
    /opt/zig/zig version
ARG TF_REPO=https://github.com/ashhart/TensorFold.git
ARG TF_REF=eea9dc9c9c8b459c0a03de7f6fe0c6f4835d69ab
RUN git init -q /tensorfold && cd /tensorfold && git remote add origin "${TF_REPO}" && \
    git fetch -q --depth 1 origin "${TF_REF}" && git checkout -q --detach FETCH_HEAD && \
    test "$(git rev-parse HEAD)" = "${TF_REF}"
# the decoders libtfvideo needs (FFmpeg 9.0.2, upstream's script) and the JPEG library the pictures need (libjpeg-turbo 3.1.4.1)
RUN cd /tensorfold && tools/zig/build_ffmpeg.sh /opt/ffmpeg >/tmp/ffmpeg.log 2>&1 && \
    curl -fsSL -o /tmp/jt.tgz https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/3.1.4.1/libjpeg-turbo-3.1.4.1.tar.gz && \
    echo "ecae8008e2cc9ade2f2c1bb9d5e6d4fb73e7c433866a056bd82980741571a022  /tmp/jt.tgz" | sha256sum -c - && \
    tar -xzf /tmp/jt.tgz -C /tmp && cd /tmp/libjpeg-turbo-3.1.4.1 && \
    cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DENABLE_STATIC=0 -DWITH_TURBOJPEG=1 -DCMAKE_INSTALL_PREFIX=/opt/jpeg >/dev/null && \
    cmake --build build -j"$(nproc)" >/dev/null && cmake --install build >/dev/null && rm -rf /tmp/jt.tgz /tmp/libjpeg-turbo-3.1.4.1
# structured output (response_format, forced tool_choice) loads libtfgrammar, built from the xgrammar release the pinned tree
# names (zig/src/platform/grammar_library.zig since TensorFold 1.1.3; zig/build/grammar.zig imports it from there)
RUN tag="$(sed -n 's/^pub const pinned = "\(.*\)";/\1/p' /tensorfold/zig/src/platform/grammar_library.zig)" && test -n "$tag" && \
    git clone -q --branch "$tag" --recurse-submodules https://github.com/mlc-ai/xgrammar /opt/xgrammar && \
    test "$(git -C /opt/xgrammar describe --tags --exact-match)" = "$tag"
# Mia's patches/ and engine/ at the pinned commit (their Dockerfile COPYs them from the checkout)
ARG MIA_REF=6b064a31dd47e4f959e9041d6129eb2bad830481
RUN git init -q /mia && cd /mia && git remote add origin https://github.com/MiaAI-Lab/Nemotron-3.5-Bolt-TensorFold-DGX-Spark.git && \
    git fetch -q --depth 1 origin "${MIA_REF}" && git checkout -q --detach FETCH_HEAD && \
    test "$(git rev-parse HEAD)" = "${MIA_REF}" && \
    cp -a /mia/patches /opt/tf-patches && cp -a /mia/engine /opt/bolt-engine
RUN cd /tensorfold && \
    for p in /opt/tf-patches/*.patch; do [ -e "$p" ] || continue; echo "applying $p"; git apply --check "$p" && git apply "$p" || exit 1; done && \
    cp /opt/bolt-engine/bolt_native.zig /opt/bolt-engine/bolt_api.zig zig/src/families/nemotron/
RUN cd /tensorfold && /opt/zig/zig build -Dnvcc=/usr/local/cuda/bin/nvcc -Dbolt-src=/opt/bolt-engine -Dffmpeg=/opt/ffmpeg \
      -Dxgrammar=/opt/xgrammar -Doptimize=fast --prefix /opt/tensorfold -j"$(nproc)" install native bolt video grammar && \
    cp -a /opt/jpeg/lib/libturbojpeg.so.0* /opt/tensorfold/native/lib/ && \
    test -x /opt/tensorfold/native/bin/tensorfold-native && \
    test -f /opt/tensorfold/native/lib/libbolt.so && test -f /opt/tensorfold/native/lib/libtfvideo.so && \
    test -f /opt/tensorfold/native/lib/libturbojpeg.so.0 && test -f /opt/tensorfold/native/lib/libtfgrammar.so
RUN mkdir -p /opt/tensorfold/share/doc/tensorfold && cd /tensorfold && \
    for f in LICENSE LICENSE.md LICENSES NOTICE THIRD_PARTY_NOTICES.md; do \
      if [ -e "$f" ]; then cp -a "$f" /opt/tensorfold/share/doc/tensorfold/ || exit 1; fi; done && \
    mkdir -p /opt/tensorfold/share/doc/tensorfold/LICENSES && \
    cp /opt/xgrammar/LICENSE /opt/tensorfold/share/doc/tensorfold/LICENSES/xgrammar-Apache-2.0.txt && \
    cp /opt/xgrammar/NOTICE /opt/tensorfold/share/doc/tensorfold/LICENSES/xgrammar-NOTICE.txt && \
    cp /opt/xgrammar/3rdparty/dlpack/LICENSE /opt/tensorfold/share/doc/tensorfold/LICENSES/dlpack-Apache-2.0.txt && \
    cp /mia/LICENSE /opt/tensorfold/share/doc/tensorfold/LICENSE.mia && \
    cp /mia/NOTICE /opt/tensorfold/share/doc/tensorfold/NOTICE.mia

FROM ${BASE_IMAGE}
COPY --from=build /opt/tensorfold /opt/tensorfold
RUN ln -s /opt/tensorfold/native/bin/tensorfold-native /usr/local/bin/tensorfold-native && \
    pip install --no-cache-dir "huggingface_hub>=1.0"
ARG PATCHES_HASH=4425be0c2259
LABEL tf.patches=${PATCHES_HASH} tf.gate=bolt
ENV HF_HOME=/root/.cache/huggingface CUDA_CACHE_PATH=/cache/nv LD_LIBRARY_PATH=/opt/tensorfold/native/lib
WORKDIR /workspace
