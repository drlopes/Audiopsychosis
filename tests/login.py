# Signs in to the pretend Spotify service, the way the browser would.
import json, re, sys, urllib.parse as U, urllib.request as R
url = re.findall(r'http://127\.0\.0\.1:9911/authorize\?\S+', open(sys.argv[1]).read())[-1]
q = dict(U.parse_qsl(U.urlparse(url).query))
R.urlopen('http://127.0.0.1:9911/ctl', U.urlencode({'j': json.dumps({'challenge': q['code_challenge']})}).encode())
R.urlopen(q['redirect_uri'] + '?' + U.urlencode({'code': 'C1', 'state': q['state']})).read()
print('signed in')
