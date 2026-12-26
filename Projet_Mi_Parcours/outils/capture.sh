#!/usr/bin/env bash
# capture.sh FICHIER.png "commande" [delai]
# Ouvre un xterm sur la session VNC :2 avec le bash et le ~/.bashrc de l'utilisateur,
# affiche le prompt reel (expansion ${PS1@P}), EXECUTE la commande, puis capture la fenetre.
set -u
OUT=$1; CMD=$2; DELAI=${3:-4}
XPID=$(pgrep -f "Xtigervnc :2" | head -1)
export DISPLAY=:2 XAUTHORITY=$(tr '\0' '\n' < /proc/$XPID/cmdline | grep -A1 -x -- -auth | tail -1)
T=$(mktemp -d); TITRE="cap$$"
printf '%s\n' "$CMD" > "$T/cmd"
cat > "$T/rc" <<RC
source ~/.bashrc
cd ~
clear
printf '%s' "\${PS1@P}" | tr -d '\001\002'; cat "$T/cmd"
eval "\$(cat "$T/cmd")"
RC
xterm -T "$TITRE" -fa 'Ubuntu Mono' -fs 13 -geometry 118x34+0+0 -bg '#0c0c0c' -fg '#ffffff' \
      -xrm 'XTerm*allowTitleOps: false' -bc -cr '#ffffff' +sb -bw 0 -e env TERM=xterm-256color bash --rcfile "$T/rc" -i &
PID=$!
sleep "$DELAI"
GEO=$(xwininfo -name "$TITRE" 2>/dev/null)
X=$(awk '/Absolute upper-left X/{print $4}' <<<"$GEO"); Y=$(awk '/Absolute upper-left Y/{print $4}' <<<"$GEO")
W=$(awk '/Width:/{print $2}' <<<"$GEO"); H=$(awk '/Height:/{print $2}' <<<"$GEO")
python3 -I -c "
from PIL import ImageGrab, ImageChops, Image; import sys
x,y,w,h=map(int,sys.argv[2:6]); im=ImageGrab.grab(xdisplay=':2').crop((x,y,x+w,y+h)).convert('RGB')
bb=ImageChops.difference(im, Image.new('RGB', im.size, im.getpixel((w-2,h-2)))).getbbox()
if bb: im=im.crop((0,0,w,min(h,bb[3]+14)))
im.save(sys.argv[1])
" "$OUT" "$X" "$Y" "$W" "$H"
kill $PID 2>/dev/null; rm -rf "$T"
echo "capture : $OUT"
