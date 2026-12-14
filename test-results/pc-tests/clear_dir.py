import os, sys
for d in sys.argv[1:]:
    if not os.path.isdir(d): continue
    for n in os.listdir(d):
        p = os.path.join(d, n)
        if os.path.isfile(p) and not os.path.islink(p): os.remove(p)
