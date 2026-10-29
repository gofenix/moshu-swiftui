#!/usr/bin/env python3
import json, subprocess
data = json.loads(subprocess.check_output(['xcrun','simctl','list','devices','available','--json']))
phones = [d for devices in data['devices'].values() for d in devices if 'iPhone' in d['name']]
if not phones: raise SystemExit('No iPhone Simulator runtime installed. Install one in Xcode Settings → Components.')
print(next((d for d in phones if d['state']=='Booted'), phones[0])['udid'])
