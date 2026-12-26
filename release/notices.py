"""Prints the licences of every package that wgpu-native can have in it. It reads the Cargo.lock of wgpu-native. release/build.sh calls it."""
import hashlib, io, re, sys, tarfile, urllib.request
for name, version, digest in re.findall(r'name = "(.+)"\nversion = "(.+)"\nsource = "registry.+"\nchecksum = "(.+)"', sys.stdin.read()):
    asked = urllib.request.Request(f"https://static.crates.io/crates/{name}/{name}-{version}.crate", headers={"User-Agent": "licence-notices"})
    data = urllib.request.urlopen(asked, timeout=60).read()
    if hashlib.sha256(data).hexdigest() != digest: sys.exit(f"{name} {version}: wrong checksum")
    with tarfile.open(fileobj=io.BytesIO(data)) as crate:
        texts = {m.name: crate.extractfile(m).read().decode(errors="replace") for m in crate if m.isfile() and re.search(r"(?i)/(licen[cs]e|copying|copyright|notice|unlicense|authors)[^/]*$", m.name)}
        about = crate.extractfile(f"{name}-{version}/Cargo.toml").read().decode()
    said = re.search(r'^license = "(.+)"', about, re.M); authors = re.search(r"^authors = \[(.*?)\]", about, re.M | re.S)
    print("=" * 80, f"{name} {version}: {said.group(1) if said else 'see below'}", sep="\n")
    if authors: print("Authors:", " ".join(authors.group(1).split()))
    if not texts: print("The package has no licence file of its own.")
    for path, text in sorted(texts.items()): print(f"--- {path}", text, sep="\n")
