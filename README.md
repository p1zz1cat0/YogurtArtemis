# Artemis Runtime for Yoghourt

English | [简体中文](README.zh-CN.md) | [日本語](README.ja.md)

This project provides the Artemis runtime for [Yoghourt](https://github.com/p1zz1cat0/Yoghourt).

## Build

Install the dependencies

``` bash
brew install cmake ninja freetype
```

Set the SDK directory

``` bash
export ARTEMIS_SDK_DIR=/path/to/SDK
```

Build Artemis from the Yoghourt repository root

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

## License

Licensed under the [MPL-2.0](https://github.com/p1zz1cat0/Yoghourt/blob/main/LICENSE).
