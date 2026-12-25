# Yoghourt 用 Artemis ランタイム

[English](README.md) | [简体中文](README.zh-CN.md) | 日本語

[Yoghourt](https://github.com/p1zz1cat0/Yoghourt) 向けに Artemis ランタイムを提供しています。

## ビルド

依存パッケージをインストールします。

``` bash
brew install cmake ninja freetype
```

SDK のディレクトリを指定します。

``` bash
export ARTEMIS_SDK_DIR=/path/to/SDK
```

Yoghourt リポジトリのルートで Artemis をビルドします。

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

## ライセンス

[MPL-2.0](https://github.com/p1zz1cat0/Yoghourt/blob/main/LICENSE) のもとで公開しています。
