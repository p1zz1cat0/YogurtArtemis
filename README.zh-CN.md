# Yoghourt 的 Artemis 运行时

[English](README.md) | 简体中文 | [日本語](README.ja.md)

为 [Yoghourt](https://github.com/p1zz1cat0/Yoghourt) 提供 Artemis 运行时支持。

## 编译

安装依赖

``` bash
brew install cmake ninja freetype
```

指定 SDK 目录

``` bash
export ARTEMIS_SDK_DIR=/path/to/SDK
```

构建 Artemis

``` bash

#!/bin/bash
set -euo pipefail

SDK="${ARTEMIS_SDK_DIR}"
BUILD="$PWD/build/artemis"
FREETYPE="$(brew --prefix freetype)"

cmake -S Vendor/ArtemisPlayer -B "$BUILD" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DARTEMIS_SDK_DIR="$SDK" \
    -DYOGHOURT_SPATIAL_PRESENTER_DIR="$PWD/RuntimeSupport/SpatialPresenter" \
    -DYOGHOURT_SURFACE_RELAY_DIR="$PWD/RuntimeSupport/SurfaceRelay" \
    -DFREETYPE_LIBRARY="$FREETYPE/lib/libfreetype.a" \
    -DFREETYPE_INCLUDE_DIRS="$FREETYPE/include/freetype2"

cmake --build "$BUILD" --parallel

```

## 许可证

采用 [MPL-2.0](https://github.com/p1zz1cat0/Yoghourt/blob/main/LICENSE)。
