#!/usr/bin/env python3
"""Tiny uiautomator helper for driving the app over adb."""
import subprocess, sys, time, re
import xml.etree.ElementTree as ET

def sh(*a):
    return subprocess.run(a, capture_output=True, text=True)

def dump():
    sh('adb','shell','uiautomator','dump','/sdcard/ui.xml')
    sh('adb','pull','/sdcard/ui.xml','/tmp/ui.xml')
    try:
        return ET.parse('/tmp/ui.xml').getroot()
    except Exception as e:
        print('dump-failed', e)
        return ET.Element('hierarchy')

def nodes(root):
    return list(root.iter('node'))

def center(n):
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', n.get('bounds',''))
    if not m: return None
    x1,y1,x2,y2 = map(int, m.groups())
    return ((x1+x2)//2, (y1+y2)//2)

def tap(n):
    c = center(n)
    if not c: return False
    sh('adb','shell','input','tap',str(c[0]),str(c[1]))
    return True

def label(n):
    t = (n.get('text') or '') + '|' + (n.get('content-desc') or '')
    return t

def texts(root, flt=None):
    out=[]
    for n in nodes(root):
        t=(n.get('text') or '').strip()
        d=(n.get('content-desc') or '').strip()
        rid=(n.get('resource-id') or '')
        if not (t or d): continue
        line=f"text={t!r} desc={d!r} id={rid} bounds={n.get('bounds')} clickable={n.get('clickable')}"
        if flt and flt.lower() not in line.lower(): continue
        out.append(line)
    return out

def find_text(root, sub):
    sub=sub.lower()
    for n in nodes(root):
        if sub in label(n).lower(): return n
    return None

def find_id(root, sub):
    for n in nodes(root):
        if sub in (n.get('resource-id') or ''): return n
    return None

def main():
    if len(sys.argv)<2:
        print('usage: ui.py texts|tap-text|tap-id|clickables|wait-text|has-text ...'); return 1
    cmd=sys.argv[1]; arg=sys.argv[2] if len(sys.argv)>2 else ''
    if cmd=='texts':
        for l in texts(dump(), arg or None): print(l)
        return 0
    if cmd=='clickables':
        for n in nodes(dump()):
            if n.get('clickable')=='true':
                print(f"{label(n)} id={n.get('resource-id')} bounds={n.get('bounds')}")
        return 0
    if cmd=='tap-text':
        n=find_text(dump(), arg)
        if n is None: print('not-found', arg); return 2
        print('tapping', label(n)); tap(n); return 0
    if cmd=='tap-id':
        n=find_id(dump(), arg)
        if n is None: print('not-found', arg); return 2
        print('tapping', label(n)); tap(n); return 0
    if cmd=='has-text':
        n=find_text(dump(), arg)
        print('yes' if n is not None else 'no'); return 0 if n is not None else 2
    if cmd=='wait-text':
        timeout=int(sys.argv[3]) if len(sys.argv)>3 else 300
        end=time.time()+timeout
        while time.time()<end:
            if find_text(dump(), arg):
                print('found', arg); return 0
            time.sleep(10)
        print('timeout', arg); return 3
    print('unknown', cmd); return 1

sys.exit(main())
