#!/bin/bash
# Builds the two DLLs of the mod with the 32-bit MinGW-w64 compiler.
#
#   Debian or Ubuntu:  apt-get install gcc-mingw-w64-i686
#   then:              ./build.sh
#
# Results go into ../mod/ITB_Access/native. No other tool is needed, and the
# same source gives the same files every time.
set -e
cd "$(dirname "$0")"
CC=i686-w64-mingw32-gcc
OUT=../mod/ITB_Access/native
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
export SOURCE_DATE_EPOCH=0

FLAGS="-std=gnu11 -O2 -Wall -Wextra -Werror -mstackrealign -march=i686"
i686-w64-mingw32-dlltool -d lua51.def -l "$WORK/liblua51.a"
i686-w64-mingw32-windres helper.rc "$WORK/res.o"
$CC $FLAGS -c helper.c -o "$WORK/helper.o" &
# The recorder runs inside the game's drawing functions. Without SSE the
# compiler cannot touch registers that carry the game's own arguments.
$CC $FLAGS -mno-sse -mno-mmx -c scene.c -o "$WORK/scene.o" &
$CC $FLAGS -mno-sse -mno-mmx -c matrix.c -o "$WORK/matrix.o" &
$CC $FLAGS -c input.c -o "$WORK/input.o" &
$CC $FLAGS -c pictures.c -o "$WORK/pictures.o" &
$CC $FLAGS -c records.c -o "$WORK/records.o" &
$CC $FLAGS -c speech.c -o "$WORK/speech.o" &
wait
$CC -shared -s -static-libgcc -Wl,--no-insert-timestamp -Wl,--enable-stdcall-fixup \
	-o "$OUT/itb_access.dll" "$WORK"/{helper,scene,matrix,pictures,input,records,speech,res}.o \
	"$WORK/liblua51.a" -lole32 -luser32

# Universal Speech, unchanged upstream source
US=../third_party/UniversalSpeech
if [ -d "$US/src" ]; then
	mkdir "$WORK/us"
	for f in "$US"/src/*.c "$US"/src/windows/*.c "$US"/src/java/java-interface.c; do
		$CC -std=gnu99 -mthreads -DRELEASE -D__USE_MINGW_ANSI_STDIO=0 -O2 -w -I"$US/include" \
			-c "$f" -o "$WORK/us/$(basename "$f" .c).o" &
	done
	wait
	$CC -shared -s -static-libgcc -Wl,--no-insert-timestamp -Wl,--add-stdcall-alias -Wl,--enable-stdcall-fixup \
		-o "$OUT/UniversalSpeech.dll" "$WORK"/us/*.o "$US/src/windows/main.def" \
		-lole32 -loleaut32 -luuid -lpsapi -lversion
fi
ls -l "$OUT"
