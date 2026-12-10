#!/usr/bin/env bash
# Builds both products into dist/ (or the folder given): models, place, zips and thumbnails.
# Needs rojo, lune, stylua and selene on PATH (see ../kit/README.md), plus python3 with Pillow.
set -euo pipefail
cd "$(dirname "$0")"
OUT="${1:-dist}"
rm -rf "$OUT" && mkdir -p "$OUT"

echo "== checks"
(cd ../kit && lune run tests/run.luau)
stylua --check -f stylua.toml wave-survival-kit data-rewards-pack
selene --config selene.toml wave-survival-kit data-rewards-pack

echo "== build"
rojo build wave-survival-kit/place.project.json -o "$OUT/WaveSurvivalKit.rbxl"
rojo build wave-survival-kit/model.project.json -o "$OUT/WaveSurvivalKit.rbxm"
rojo build data-rewards-pack/model.project.json -o "$OUT/SafeDataDailyRewards.rbxm"
lune run tests/check_builds.luau "$OUT"

echo "== package"
python3 thumbnails/make_thumbnails.py "$OUT/thumbnails"
VERSION=$(grep -m1 -oE '^## [0-9]+\.[0-9]+\.[0-9]+' CHANGELOG.md | cut -c4-)

pkg() { # name, files...
	local name="$1"; shift
	local dir="$OUT/$name"
	mkdir -p "$dir"
	cp "$@" "$dir/"
	cp LICENSE.md CHANGELOG.md "$dir/"
	(cd "$OUT" && zip -qr "$name-v$VERSION.zip" "$name")
	rm -rf "$dir"
}
cp wave-survival-kit/docs/README.md "$OUT/README-wave.md"
cp data-rewards-pack/docs/README.md "$OUT/README-data.md"
mkdir -p "$OUT/tmp-wave" "$OUT/tmp-data"
cp "$OUT/README-wave.md" "$OUT/tmp-wave/README.md"
cp "$OUT/README-data.md" "$OUT/tmp-data/README.md"
pkg WaveSurvivalKit "$OUT/WaveSurvivalKit.rbxl" "$OUT/WaveSurvivalKit.rbxm" "$OUT/tmp-wave/README.md"
pkg SafeDataDailyRewards "$OUT/SafeDataDailyRewards.rbxm" "$OUT/tmp-data/README.md"
rm -rf "$OUT/tmp-wave" "$OUT/tmp-data" "$OUT/README-wave.md" "$OUT/README-data.md"
cp -r listings "$OUT/listings"
echo "== done: $OUT"
ls -la "$OUT"
