import json
d=open('data.json').read().replace('</','<\\/')
t=open('index.tpl.html').read()
open('index.html','w').write(t.replace('__DATA__',d))
