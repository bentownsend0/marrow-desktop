#!/bin/bash
# Makes a release from the last commit: build/release/marrow-VERSION.tar.gz and the install.sh that fetches it. Runs on the Mac. `make release` calls it.
# The programs are built in the virtual machine NAME. URL is the folder where the two files will be.
# usage: build.sh NAME URL
set -euo pipefail
cd "$(dirname "$0")/.."
vm=$1 url=${2%/} out=build/release
[ -n "$url" ] || { echo "Say where the release will be: make release FROM=https://..." >&2; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "There are changes that are not committed" >&2; exit 1; }
version=$(git log -1 --date=format:%Y.%m.%d --format=%cd-%h); name=marrow-$version.tar.gz
rm -rf "$out"; mkdir -p "$out/marrow"; new=$out/marrow
make --no-print-directory vm desktop VM="$vm"

git archive HEAD LICENSE vm release/marrow docs/design/mockups/wallpaper-{light,dark}.jpg | tar -x -C "$new"
mv "$new/release/marrow" "$new/"; rmdir "$new/release"; rm -rf "$new"/vm/{build.sh,check*.sh,control,blood.patch,shot.sh,picture.py}
echo "$version" > "$new/VERSION"
# Debian's image with the full kernel, so that the first start needs no restart. And no program is built there, so it needs less.
. release/image.env
sed -i '' -e "s|location: .*|location: $IMAGE_URL|" -e "s|digest: .*|digest: sha512:$IMAGE_SHA512|" -e 's/^cpus: .*/cpus: 4/' -e 's/^memory: .*/memory: 4GiB/' "$new/vm/marrow.yaml"
echo '# A release of Marrow made this machine.' >> "$new/vm/marrow.yaml"   # release/marrow looks for this line before it touches a machine
# The programs and their licences. labwc is GPL-2.0-only, so its source comes with it. How it is built is in vm/provision.sh.
limactl shell --workdir / "$vm" bash -s <<'IN' | tar -x -C "$new"
set -euo pipefail
tmp=$(mktemp -d); trap 'rm -rf "${tmp:?}"' EXIT; cd "$tmp"
mkdir -p vm/built/bin licences labwc-source
cp /opt/marrow/bin/{files,terminal,settings,prompt,wallpaper,menu_bar,dock} vm/built/bin/
cp /usr/local/libexec/marrow-control /usr/local/bin/labwc /usr/local/lib/libwgpu_native.so vm/built/
for file in LICENSE THIRD-PARTY-NOTICES.md UNICODE-LICENSE.txt; do git -C ~/blood show "HEAD:$file" > "licences/blood-$file"; done
(cd labwc-source; apt-get source -qq --download-only labwc >/dev/null 2>&1; [ -e *.dsc ]; tar -xOf *.orig.tar.* --wildcards '*/LICENSE' > ../licences/labwc-LICENSE)
tar -c *
IN
cp "$new/vm/labwc.patch" "$new/labwc-source/"
. vm/pins.env
wgpu=$(cut -d/ -f8 <<< "$WGPU_URL"); for file in LICENSE.MIT LICENSE.APACHE; do curl -fsS -o "$new/licences/wgpu-native-$file" "https://raw.githubusercontent.com/gfx-rs/wgpu-native/$wgpu/$file"; done
curl -fsS "https://raw.githubusercontent.com/gfx-rs/wgpu-native/$wgpu/Cargo.lock" | python3 -I release/notices.py > "$new/licences/wgpu-native-packages.txt"
# Rust's own library is in there too. The program says which Rust made it.
rust=$(grep -aoE 'rustc version [0-9.]+' "$new/vm/built/libwgpu_native.so" | head -1); mkdir "$new/licences/rust-library"
curl -fsS "https://static.rust-lang.org/dist/rustc-${rust##* }-aarch64-unknown-linux-gnu.tar.xz" | tar -xJ -s '|.*/||' -C "$new/licences/rust-library" '*/LICENSE-MIT' '*/LICENSE-APACHE' '*/COPYRIGHT' '*/COPYRIGHT-library.html'
COPYFILE_DISABLE=1 tar -cz --no-xattrs --uid 0 --gid 0 --uname root --gname root -f "$out/$name" -C "$new" .
sum=$(shasum -a 256 "$out/$name" | cut -d' ' -f1)
sed -e "s|@FROM@|$url/$name|" -e "s|@SUM@|$sum|" release/install.sh > "$out/install.sh"
rm -rf "${new:?}"; ls -l "$out"
