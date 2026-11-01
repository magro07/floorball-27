#!/bin/bash
# Größen der Android-Pakete. Aufruf: tools/mobil/groesse.sh <ordner mit floorball27.aab>
export LC_ALL=C
ordner=${1:?Ordner}
ziel=500
for f in "$ordner"/floorball27.aab "$ordner"/floorball27-debug.apk; do
	[ -f "$f" ] && printf "%-24s %6.1f MB (Ziel unter %d MB)\n" "$(basename "$f")" "$(echo "$(stat -c %s "$f") / 1048576" | bc -l)" "$ziel"
done
