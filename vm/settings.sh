#!/bin/bash
# Lima keeps settings files of its own and merges them into every machine. They can open what marrow.yaml closes.
# This stops if they would change Marrow's machine. Lima works out the final settings twice, the second time with
# an empty folder in place of its own, so it does not matter how those files are named or linked.
set -euo pipefail
cd "$(dirname "$0")"
empty=$(mktemp -d); trap 'rm -rf "${empty:?}"' EXIT
here=$(limactl template copy --fill marrow.yaml -)
plain=$(LIMA_HOME=$empty limactl template copy --fill marrow.yaml -)
[ -n "$plain" ] && [ "$here" = "$plain" ] && exit   # the difference is not shown, because it can hold a password
echo "Lima's own settings in ${LIMA_HOME:-$HOME/.lima}/_config (default, override or base.yaml) would change this machine." >&2
echo "Move them away, or keep Marrow's machines apart from your others by setting LIMA_HOME to a new folder." >&2; exit 1
