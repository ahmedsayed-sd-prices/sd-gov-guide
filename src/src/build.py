import json
def j(f): return open(f).read().replace('</','<\\/')
t=open('index.tpl.html').read()
t=t.replace('__DATA__',j('data.json')).replace('__SAFE__',j('safe.json')).replace('__USSD__',j('ussd.json'))
open('index.html','w').write(t)
