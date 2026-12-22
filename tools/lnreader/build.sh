#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
npm ci
./node_modules/.bin/esbuild entry.mjs --bundle --format=iife --target=es2019 --inject:./shim.mjs \
  --outfile=../../assets/js/lnreader_cheerio.js
