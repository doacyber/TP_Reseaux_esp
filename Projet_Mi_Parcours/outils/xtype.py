#!/usr/bin/env python3
"""xtype.py : clavier / souris simules sur la session VNC :2 (XTEST, via ctypes).
  xtype.py type "texte"      tape le texte
  xtype.py key Return        touche (nom de keysym X : Return, Tab, Escape...)
  xtype.py click X Y         clic gauche
  xtype.py typefile FICHIER  tape le contenu d'un fichier (sans l'afficher)
"""
import ctypes, os, re, subprocess, sys, time

def auth():
    pid = subprocess.run(['pgrep', '-f', 'Xtigervnc :2'], capture_output=True, text=True).stdout.split()[0]
    args = open(f'/proc/{pid}/cmdline', 'rb').read().split(b'\0')
    return args[args.index(b'-auth') + 1].decode()

os.environ['XAUTHORITY'] = auth()
X = ctypes.CDLL('libX11.so.6'); T = ctypes.CDLL('libXtst.so.6')
X.XOpenDisplay.restype = ctypes.c_void_p
X.XStringToKeysym.restype = ctypes.c_ulong
X.XKeysymToKeycode.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
T.XTestFakeKeyEvent.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_int, ctypes.c_ulong]
T.XTestFakeButtonEvent.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_int, ctypes.c_ulong]
T.XTestFakeMotionEvent.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_ulong]
X.XFlush.argtypes = [ctypes.c_void_p]
X.XSync.argtypes = [ctypes.c_void_p, ctypes.c_int]
d = X.XOpenDisplay(b':2')
if not d: sys.exit('affichage :2 inaccessible')

NOMS = {' ': 'space', '\n': 'Return', '\t': 'Tab'}
SHIFT = X.XKeysymToKeycode(d, X.XStringToKeysym(b'Shift_L'))

def keysym(c):
    if c in NOMS: return X.XStringToKeysym(NOMS[c].encode())
    return 0x1000000 + ord(c) if ord(c) > 0xff else ord(c)

def press(kc, shift=False):
    if shift: T.XTestFakeKeyEvent(d, SHIFT, 1, 0)
    T.XTestFakeKeyEvent(d, kc, 1, 0); T.XTestFakeKeyEvent(d, kc, 0, 0)
    if shift: T.XTestFakeKeyEvent(d, SHIFT, 0, 0)
    X.XSync(d, 0); time.sleep(0.03)

US_SHIFT = '~!@#$%^&*()_+{}|:"<>?ABCDEFGHIJKLMNOPQRSTUVWXYZ'
def typ(text):
    for c in text:
        ks = keysym(c); kc = X.XKeysymToKeycode(d, ks)
        if not kc: sys.exit(f'caractere non tapable : {c!r}')
        press(kc, c in US_SHIFT)

cmd = sys.argv[1]
if cmd == 'type': typ(sys.argv[2])
elif cmd == 'typefile': typ(open(sys.argv[2]).read().rstrip('\n'))
elif cmd == 'key': press(X.XKeysymToKeycode(d, X.XStringToKeysym(sys.argv[2].encode())))
elif cmd == 'click':
    T.XTestFakeMotionEvent(d, -1, int(sys.argv[2]), int(sys.argv[3]), 0)
    T.XTestFakeButtonEvent(d, 1, 1, 0); T.XTestFakeButtonEvent(d, 1, 0, 0); X.XFlush(d)
X.XFlush(d)
