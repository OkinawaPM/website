#!/bin/sh
set -eu

BOOTSTRAP_VERSION=5.3.9
JQUERY_VERSION=4.1.0

cd "$(dirname "$0")/.."
asset_dir=$(mktemp -d)
trap 'rm -rf "$asset_dir"' EXIT HUP INT TERM

npm pack "bootstrap@$BOOTSTRAP_VERSION" "jquery@$JQUERY_VERSION" --pack-destination "$asset_dir" --silent >/dev/null

tar -xOzf "$asset_dir/bootstrap-$BOOTSTRAP_VERSION.tgz" package/dist/css/bootstrap.min.css > share/static/css/bootstrap.min.css
tar -xOzf "$asset_dir/bootstrap-$BOOTSTRAP_VERSION.tgz" package/dist/css/bootstrap.min.css.map > share/static/css/bootstrap.min.css.map
tar -xOzf "$asset_dir/bootstrap-$BOOTSTRAP_VERSION.tgz" package/dist/js/bootstrap.bundle.min.js > share/static/js/bootstrap.bundle.min.js
tar -xOzf "$asset_dir/bootstrap-$BOOTSTRAP_VERSION.tgz" package/dist/js/bootstrap.bundle.min.js.map > share/static/js/bootstrap.bundle.min.js.map
tar -xOzf "$asset_dir/jquery-$JQUERY_VERSION.tgz" package/dist/jquery.min.js > share/static/js/jquery.min.js

mkdir -p share/static/licenses
tar -xOzf "$asset_dir/bootstrap-$BOOTSTRAP_VERSION.tgz" package/LICENSE > share/static/licenses/bootstrap.txt
tar -xOzf "$asset_dir/jquery-$JQUERY_VERSION.tgz" package/LICENSE.txt > share/static/licenses/jquery.txt
