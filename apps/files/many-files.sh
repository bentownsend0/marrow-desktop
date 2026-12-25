#!/usr/bin/env bash
# Makes the new folder FOLDER with 10,000 empty files in it, with names from 1 to 200 characters.
# usage: many-files.sh FOLDER
set -euo pipefail
mkdir -- "$1"; cd -- "$1"
python3 -I -c '
import string
words = "minutes of the garden club, spring and autumn, second draft " * 4
for n in range(10000):
    # 50 names of each length. The first letter tells them apart.
    open((string.ascii_letters[n // 200] + words)[:n % 200 + 1], "x").close()'
