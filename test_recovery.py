#!/usr/bin/env python3
"""Offline apply/reapply/undo checks; all filesystem mutations stay in a temp dir."""
import ast
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile

SOURCE = (Path(__file__).parent / 'recover-google-ai-macos.sh').read_text().split("<<'PY'\n", 1)[1].rsplit('\nPY\n', 1)[0]
OLD_RESOLVER = ast.literal_eval(re.search(r'^expected_resolver = (.+)$', SOURCE, re.M).group(1))
DOMAINS = ['daily-cloudcode-pa.googleapis.com', 'cloudcode-pa.googleapis.com', 'generativelanguage.googleapis.com', 'aicode.googleapis.com']
LEGACY = '# BEGIN ANTIGRAVITY-BYPASS-RUSSIA\n'+''.join('45.131.64.204 '+d+'\n' for d in DOMAINS)+'# END ANTIGRAVITY-BYPASS-RUSSIA\n'


def check(original, legacy=False):
    with tempfile.TemporaryDirectory() as temp:
        base = Path(temp)
        hosts, resolver, state = base/'hosts', base/'resolver', base/'state'
        hosts.write_text(original)
        if legacy:
            resolver.write_text(OLD_RESOLVER)
        code = SOURCE.replace("Path('/etc/hosts')", 'Path('+repr(str(hosts))+')').replace("Path('/etc/resolver/robinfrontend-pa.googleapis.com')", 'Path('+repr(str(resolver))+')').replace("Path('/var/db/google-ai-recovery-20261211')", 'Path('+repr(str(state))+')')
        code = code.replace('if os.geteuid()!=0:', 'if False:').replace('from pathlib import Path', 'from pathlib import Path\nos.system=lambda *_: 0')
        script = base/'helper.py'
        script.write_text(code)

        def run(action, success=True):
            result = subprocess.run([sys.executable, str(script), action], capture_output=True, text=True)
            assert (result.returncode == 0) == success, (action, result.stdout, result.stderr)

        run('status')
        run('apply')
        assert not resolver.exists()
        assert hosts.read_text().count('31.58.216.201') == 5
        run('undo')
        assert hosts.read_text() == original  # No foreign additions: byte-exact restore.
        run('apply')
        snapshot = (state/'state.json').read_bytes()
        run('apply')
        # Reapply restores a missing Gemini block without replacing the snapshot.
        text = hosts.read_text()
        hosts.write_text(re.sub(r'\n# BEGIN GEMINI-RECOVERY-20261211\n.*?# END GEMINI-RECOVERY-20261211\n', '', text, flags=re.S))
        run('apply')
        assert (state/'state.json').read_bytes() == snapshot
        # Foreign entries must survive undo.
        hosts.write_text(hosts.read_text()+'127.0.0.1 unrelated.test\n')
        run('undo')
        separator = '' if original.endswith('\n') else '\n'
        assert hosts.read_text() == original+separator+'127.0.0.1 unrelated.test\n'
        assert resolver.exists() == legacy
        if legacy:
            assert resolver.read_text() == OLD_RESOLVER
        run('apply')
        hosts.write_text(hosts.read_text().replace('31.58.216.201 aicode.googleapis.com', '1.2.3.4 aicode.googleapis.com'))
        run('apply', False)
        run('undo', False)


for original in ('127.0.0.1 localhost\n', '127.0.0.1 localhost'):
    check(original)
check('127.0.0.1 localhost\n'+LEGACY, legacy=True)
# An unmanaged domain entry must not be silently overwritten on a fresh machine.
with tempfile.TemporaryDirectory() as temp:
    base = Path(temp)
    hosts = base/'hosts'
    hosts.write_text('127.0.0.1 localhost\n1.2.3.4 robinfrontend-pa.googleapis.com\n')
    code = SOURCE.replace("Path('/etc/hosts')", 'Path('+repr(str(hosts))+')').replace("Path('/etc/resolver/robinfrontend-pa.googleapis.com')", 'Path('+repr(str(base/'resolver'))+')').replace("Path('/var/db/google-ai-recovery-20261211')", 'Path('+repr(str(base/'state'))+')').replace('if os.geteuid()!=0:', 'if False:')
    script = base/'helper.py'
    script.write_text(code)
    result = subprocess.run([sys.executable, str(script), 'apply'], capture_output=True, text=True)
    assert result.returncode != 0 and not (base/'state').exists()
print('PASS: fresh Mac (with/without final newline), reapply, safe undo, conflicts, legacy upgrade')
