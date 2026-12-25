"""Install persistent client and append agent instructions without replacing user files."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

if sys.argv[1:] == ['keygen']:
    sshdir = Path('/config/.ssh')
    sshdir.mkdir(exist_ok=True)
    sshdir.chmod(0o700)
    key = sshdir / 'id_hostrun_windows'
    if not key.exists():
        subprocess.run(['ssh-keygen', '-q', '-t', 'ed25519', '-N', '', '-f', str(key), '-C', 'goldcage-windows-hostrun'], check=True)
    for path in (sshdir, key, key.with_suffix('.pub')):
        os.chown(path, int(os.environ.get('PUID', 1000)), int(os.environ.get('PGID', 1000)))
    sys.exit(0)

source = Path('/tmp/goldcage-hostrun-package')
home = Path('/config')
dest = home / '.config/goldcage-windows-hostrun'
dest.mkdir(parents=True, exist_ok=True)
shutil.copyfile('/tmp/goldcage-hostrun-config.json', dest / 'config.json')
bindir = home / '.local/bin'
bindir.mkdir(parents=True, exist_ok=True)
for name in ('hostrun', 'hostrun-windows'):
    target = bindir / name
    if target.is_symlink():
        target.unlink()
    shutil.copyfile(source / 'hostrun-client.py', target)
    target.chmod(0o755)
startup = Path('/custom-cont-init.d/99-windows-hostrun')
startup.write_text('#!/bin/bash\nln -sf /config/.local/bin/hostrun /usr/local/bin/hostrun\nln -sf /config/.local/bin/hostrun-windows /usr/local/bin/hostrun-windows\n', encoding='utf-8')
startup.chmod(0o755)
for name in ('hostrun', 'hostrun-windows'):
    link = Path('/usr/local/bin') / name
    if link.exists() and not link.is_symlink():
        backup = link.with_name(name + '.mac-original')
        if not backup.exists():
            shutil.copyfile(link, backup)
    link.unlink(missing_ok=True)
    link.symlink_to(bindir / name)
begin = '<!-- goldcage-windows-hostrun:begin -->'
end = '<!-- goldcage-windows-hostrun:end -->'
instructions = (source / 'agent-instructions.md').read_text(encoding='utf-8')
block = begin + '\n' + instructions + '\n' + end
for target in (home / '.claude/CLAUDE.md', home / '.codex/AGENTS.md'):
    target.parent.mkdir(parents=True, exist_ok=True)
    text = target.read_text(encoding='utf-8') if target.exists() else ''
    if begin in text:
        start = text.index(begin)
        finish = text.index(end, start) + len(end)
        text = text[:start] + block + text[finish:]
    else:
        text += '\n\n' + block + '\n'
    target.write_text(text, encoding='utf-8')
print('Windows hostrun client and Claude/Codex instructions installed.')
