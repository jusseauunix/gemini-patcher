#!/usr/bin/python3
"""Offline status checks using the shipped shell functions and temporary files only."""
import json
from pathlib import Path
import shlex
import subprocess
import tempfile


HERE = Path(__file__).resolve().parent
BACKEND = HERE / "gemini-patcher.sh"
SOURCE = BACKEND.read_text()
FUNCTIONS = SOURCE.split('\naction=', 1)[0]
assert len(FUNCTIONS) < len(SOURCE), "Missing backend action boundary"


def shell(code):
    result = subprocess.run(
        ["/bin/bash", "-c", FUNCTIONS + "\n" + code],
        text=True, capture_output=True, check=False,
    )
    assert result.returncode == 0, (result.returncode, result.stdout, result.stderr)
    return result.stdout


def status(path, running=True, relay="45.131.64.204", system="45.131.64.204"):
    result = shell("\n".join([
        "resolver_file=" + shlex.quote(str(path)),
        "recovery_present() { return 1; }",
        "recovery_owned() { return 1; }",
        "relay_running() { " + ("return 0" if running else "return 1") + "; }",
        "relay_addresses() { printf '%s\\n' " + shlex.quote(relay) + "; }",
        "system_addresses() { printf '%s\\n' " + shlex.quote(system) + "; }",
        "show_status --json",
    ]))
    data = json.loads(result)
    assert set(data) == {"patched", "healthy", "state", "message"}
    assert type(data["patched"]) is bool and type(data["healthy"]) is bool
    assert isinstance(data["message"], str) and data["message"]
    return data


def expect(path, state, patched=False, healthy=False, **kwargs):
    data = status(path, **kwargs)
    assert (data["state"], data["patched"], data["healthy"]) == (state, patched, healthy), data


def main():
    expected = shell('printf "%s\\n" "$expected"')
    # Keep compatibility with the resolver rule proven in the original patch.
    old_script = HERE / "original-resolver.sh"
    old_prefix = old_script.read_text().split('\nfail()', 1)[0]
    old_expected = subprocess.check_output(
        ["/bin/bash", "-c", old_prefix + '\nprintf "%s\\n" "$expected"'], text=True
    )
    assert expected == old_expected, "Existing installed rule would be rejected"

    with tempfile.TemporaryDirectory(prefix="gemini-patcher-check-") as directory:
        root = Path(directory)
        resolver = root / "resolver"
        expect(resolver, "missing")
        resolver.write_text(expected)
        expect(resolver, "ready", patched=True, healthy=True)
        expect(resolver, "relay_down", patched=True, running=False)
        expect(resolver, "dns_unavailable", patched=True, relay="")
        expect(resolver, "dns_mismatch", patched=True, system="46.183.16.225")
        expect(resolver, "dns_mismatch", patched=True, system="")
        expect(resolver, "ready", patched=True, healthy=True,
               relay="45.131.64.204\n31.58.216.201", system="31.58.216.201")
        resolver.write_text("nameserver 8.8.8.8\n")
        expect(resolver, "conflict")
        assert resolver.read_text() == "nameserver 8.8.8.8\n"
        resolver.write_text(expected + "# changed\n")
        expect(resolver, "conflict")
        resolver.unlink()
        target = root / "target"
        target.write_text(expected)
        resolver.symlink_to(target)
        expect(resolver, "conflict")
        assert target.read_text() == expected
        target.unlink()  # A dangling symlink must also be preserved and rejected.
        expect(resolver, "conflict")

    # Missing Gemini marker must not bypass an existing recovery snapshot.
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        hosts, snapshot, resolver = root/"hosts", root/"state.json", root/"resolver"
        hosts.write_text("127.0.0.1 localhost\n")
        snapshot.write_text("{}")
        helper = root/"recover-google-ai-macos.sh"
        helper.write_text("#!/bin/bash\nprintf 'helper-refused-incomplete-blocks\\n'\nexit 1\n")
        code = SOURCE.replace("/etc/hosts", shlex.quote(str(hosts))).replace("/var/db/google-ai-recovery-20261211/state.json", shlex.quote(str(snapshot)))
        code = code.replace('\naction=', '\nrequire_admin() { return 0; }\nflush_dns() { return 0; }\nresolver_file='+shlex.quote(str(resolver))+'\naction=', 1)
        script = root/"backend.sh"
        script.write_text(code)
        result = subprocess.run(["/bin/bash", str(script), "undo"], capture_output=True, text=True)
        assert result.returncode == 1 and "helper-refused-incomplete-blocks" in result.stdout, result
        snapshot.unlink()
        result = subprocess.run(["/bin/bash", str(script), "undo"], capture_output=True, text=True)
        assert result.returncode == 0 and "Патч снят" in result.stdout, result

    filtered = shell("printf '%s\\n' 45.131.64.204 127.0.0.1 0.1.1.1 999.1.1.1 224.1.1.1 garbage | valid_addresses")
    assert filtered == "45.131.64.204\n", filtered
    print("Backend offline checks passed: 11 status cases, marker compatibility, IPv4 filtering.")


if __name__ == "__main__":
    main()
