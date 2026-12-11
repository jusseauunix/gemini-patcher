#!/bin/bash
set -euo pipefail
python_bin=''
for candidate in /opt/homebrew/opt/python@3.14/bin/python3.14 /usr/local/opt/python@3.14/bin/python3.14 /usr/bin/python3; do
  if [[ -x "$candidate" ]]; then python_bin="$candidate"; break; fi
done
[[ -n "$python_bin" ]] || { printf 'Python 3 is required. Install Gemini Patcher with Homebrew.\n' >&2; exit 1; }
exec "$python_bin" - "$@" <<'PY'
import sys, os, re, json, shutil, tempfile
from pathlib import Path
cmd = sys.argv[1] if len(sys.argv)>1 else 'status'
# Fixed system paths; no caller-controlled configuration or downloaded code.
hosts = Path('/etc/hosts'); resolver = Path('/etc/resolver/robinfrontend-pa.googleapis.com')
state = Path('/var/db/google-ai-recovery-20261211')
ag_start = '# BEGIN ANTIGRAVITY-BYPASS-RUSSIA\n'
ag_end = '# END ANTIGRAVITY-BYPASS-RUSSIA\n'
gem = '\n# BEGIN GEMINI-RECOVERY-20261211\n31.58.216.201 robinfrontend-pa.googleapis.com\n# END GEMINI-RECOVERY-20261211\n'
domains = ['daily-cloudcode-pa.googleapis.com','cloudcode-pa.googleapis.com','generativelanguage.googleapis.com','aicode.googleapis.com']
expected_resolver = '# GEMINI-MACOS-BYPASS\n# Added to an existing Antigravity DNS relay; remove with this script\'s undo command.\ndomain robinfrontend-pa.googleapis.com\nnameserver 127.0.0.1\nport 53\nsearch_order 1\ntimeout 5\n'
def block(text):
    found = re.findall(re.escape(ag_start)+r'.*?'+re.escape(ag_end), text, re.S)
    if not found and 'ANTIGRAVITY-BYPASS-RUSSIA' not in text: return ''
    if len(found)!=1: raise RuntimeError('Expected exactly one Antigravity managed block')
    lines=found[0].splitlines()[1:-1]
    if len(lines)!=4 or {tuple(l.split())[1:] for l in lines}!={(d,) for d in domains}:
        raise RuntimeError('Unexpected managed block; refusing to change it')
    if any(len(l.split())!=2 for l in lines): raise RuntimeError('Unexpected hosts entry')
    return found[0]
def write_hosts(text):
    info=hosts.stat(); fd,name=tempfile.mkstemp(dir=str(hosts.parent),prefix='.google-ai-')
    try:
        with os.fdopen(fd,'w') as f: f.write(text); f.flush(); os.fsync(f.fileno())
        os.chmod(name,info.st_mode & 0o777); os.chown(name,info.st_uid,info.st_gid)
        os.replace(name,hosts)
    finally:
        if os.path.exists(name): os.unlink(name)
try:
    if hosts.is_symlink(): raise RuntimeError('Hosts is a symlink; refusing')
    if resolver.is_symlink(): raise RuntimeError('Resolver is a symlink; refusing')
    text=hosts.read_text()
    if cmd=='status':
        print(block(text),end=''); print('Gemini recovery block:',gem in text)
        print('Old resolver:', 'absent' if not resolver.exists() else 'ours' if resolver.read_text()==expected_resolver else 'foreign')
        try: print('Undo snapshot:', (state/'state.json').exists())
        except PermissionError: print('Undo snapshot: administrator access required')
        sys.exit(0)
    if cmd not in ('apply','undo'): raise RuntimeError('Usage: script [apply|status|undo]')
    if os.geteuid()!=0: raise RuntimeError('Run apply/undo with sudo or macOS administrator authorization')
    if cmd=='apply':
        if (state/'state.json').exists():
            saved=json.loads((state/'state.json').read_text())
            current=block(text)
            if current not in (saved['old_ag'],saved['new_ag'].lstrip('\n')):
                raise RuntimeError('Managed Antigravity block changed; refusing reapply')
            if text.count(gem)>1 or ('GEMINI-RECOVERY-20261211' in text and text.count(gem)!=1):
                raise RuntimeError('Gemini block changed; refusing reapply')
            outside=(text.replace(current,'',1) if current else text).replace(gem,'',1)
            for line in outside.splitlines():
                if set(line.split('#',1)[0].split()[1:]) & set(domains+['robinfrontend-pa.googleapis.com']):
                    raise RuntimeError('Conflicting unmanaged hosts entry; refusing reapply')
            if resolver.exists() and (not saved['removed_resolver'] or resolver.read_text()!=expected_resolver):
                raise RuntimeError('Resolver changed; refusing reapply')
            updated=text.replace(current,saved['new_ag'].lstrip('\n'),1) if current else text+saved['new_ag']
            if gem not in updated: updated+=gem
            if updated!=text: write_hosts(updated)
            if resolver.exists(): resolver.unlink()
            os.system('/usr/bin/dscacheutil -flushcache'); os.system('/usr/bin/killall -HUP mDNSResponder 2>/dev/null')
            print('Recovery reapplied; original snapshot preserved'); sys.exit(0)
        old=block(text); outside=text.replace(old,'',1) if old else text
        if '# BEGIN GEMINI-RECOVERY-20261211' in text: raise RuntimeError('Existing Gemini block without snapshot')
        for line in outside.splitlines():
            if set(line.split('#',1)[0].split()[1:]) & set(domains+['robinfrontend-pa.googleapis.com']):
                raise RuntimeError('Conflicting unmanaged hosts entry; refusing')
        if resolver.exists() and (resolver.is_symlink() or resolver.read_text()!=expected_resolver):
            raise RuntimeError('Resolver differs from our exact old file; refusing')
        new=('\n' if not old and text and not text.endswith('\n') else '')+ag_start+''.join('31.58.216.201 '+d+'\n' for d in domains)+ag_end
        state.mkdir(mode=0o700,parents=True,exist_ok=True)
        shutil.copy2(hosts,state/'hosts.before')
        removed=resolver.exists()
        if removed: shutil.copy2(resolver,state/'resolver.before')
        (state/'state.json').write_text(json.dumps({'old_ag':old,'new_ag':new,'removed_resolver':removed}))
        write_hosts((text.replace(old,new,1) if old else text+new)+gem)
        if removed: resolver.unlink()
        print('Applied; snapshot:',state)
    else:
        saved=json.loads((state/'state.json').read_text())
        if text.count(saved['new_ag'])!=1 or text.count(gem)!=1: raise RuntimeError('Managed blocks changed; refusing undo')
        if saved['removed_resolver'] and resolver.exists(): raise RuntimeError('Resolver recreated; refusing to overwrite it')
        restored=saved['old_ag']
        if not restored and saved['new_ag'].startswith('\n') and text.partition(gem)[2]:
            restored='\n'  # Keep later foreign entries on a separate line.
        write_hosts(text.replace(saved['new_ag'],restored,1).replace(gem,'',1))
        if saved['removed_resolver']: shutil.copy2(state/'resolver.before',resolver)
        (state/'state.json').rename(state/'state.undone.json')
        print('Undone; unrelated hosts entries preserved')
    os.system('/usr/bin/dscacheutil -flushcache'); os.system('/usr/bin/killall -HUP mDNSResponder 2>/dev/null')
except (OSError,ValueError,RuntimeError) as e:
    print('ERROR:',e,file=sys.stderr); sys.exit(1)
PY
