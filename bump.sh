#!/usr/bin/env bash
# bump.sh OLD NEW - move every version stamp in init.lua from OLD to NEW.
#
# The historical notes in the other modules name the build that made each
# change and must NOT move, so only init.lua is touched: its header, the
# version field the loader reads, and the two lines the log opens with.
set -euo pipefail

if [ $# -ne 2 ]; then
	echo "usage: bump.sh OLD NEW   (e.g. bump.sh 2.11.94 2.11.95)" >&2
	exit 2
fi

OLD="$1"
NEW="$2"
INIT="$(dirname "$0")/work/ITB_Speech/scripts/init.lua"

if [ ! -f "$INIT" ]; then
	echo "bump.sh: $INIT is not there" >&2
	exit 1
fi

COUNT="$(grep -c -- "$OLD" "$INIT" || true)"
if [ "$COUNT" -eq 0 ]; then
	echo "bump.sh: init.lua does not mention $OLD" >&2
	exit 1
fi

# Only the four real stamps move. A bare "2.13.4" inside a comment is a
# note about what that build did, and a blind sed rewrites history: the
# 2.13.5 bump relabelled three of 2.13.4's own notes as 2.13.5 before
# this was narrowed.
sed -i \
	-e "1s/$OLD/$NEW/" \
	-e "s/^\(\tversion = \"\)$OLD\(\",\)/\1$NEW\2/" \
	-e "s/LOG(\"ITB Speech $OLD: initialization successful\")/LOG(\"ITB Speech $NEW: initialization successful\")/" \
	-e "s/LOG(\"ITB Speech: loading successful ($OLD)\")/LOG(\"ITB Speech: loading successful ($NEW)\")/" \
	"$INIT"

MOVED="$(grep -c -- "$NEW" "$INIT" || true)"
echo "bump.sh: $MOVED stamp(s) now read $NEW in init.lua (of $COUNT mentions of $OLD)"
grep -n -- "$NEW" "$INIT"

LEFT="$(grep -c -- "$OLD" "$INIT" || true)"
if [ "$LEFT" -gt 0 ]; then
	echo "bump.sh: $LEFT mention(s) of $OLD left, which are notes about what that build did:"
	grep -n -- "$OLD" "$INIT"
fi
