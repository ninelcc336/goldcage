"""Run on the Windows host through authenticated SSH. No listening network server."""
import base64
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time
import winreg

ROOT = Path(__file__).resolve().parent
JOBS = ROOT / 'jobs'
CONF = json.loads((ROOT / 'bridge.json').read_text(encoding='utf-8-sig'))
os.environ['PYTHONUTF8'] = '1'
os.environ['PYTHONIOENCODING'] = 'utf-8'
extra = []
for hive, key in ((winreg.HKEY_LOCAL_MACHINE, r'SYSTEM\CurrentControlSet\Control\Session Manager\Environment'),
                  (winreg.HKEY_CURRENT_USER, r'Environment')):
    with winreg.OpenKey(hive, key) as handle:
        extra.append(os.path.expandvars(winreg.QueryValueEx(handle, 'Path')[0]))
os.environ['PATH'] = ';'.join(CONF['tool_dirs'] + extra + [os.environ.get('PATH', '')])


def execute(req):
    if not Path(req['cwd']).is_dir():
        print('Windows working directory does not exist: ' + req['cwd'], file=sys.stderr)
        return 2
    if 'script' in req:
        prelude = "[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false); $OutputEncoding=[Console]::OutputEncoding; $ErrorActionPreference='Stop'; $global:LASTEXITCODE=0; "
        script = prelude + req['script'] + '; if (-not $?) {exit 1}; exit $LASTEXITCODE'
        argv = ['powershell.exe', '-NoLogo', '-NoProfile', '-NonInteractive', '-EncodedCommand',
                base64.b64encode(script.encode('utf-16-le')).decode()]
    else:
        argv = req['argv']
        executable = shutil.which(argv[0])
        # Node installations include Unix extensionless shims next to npm.cmd.
        # Windows must select a native executable or its Windows command shim.
        if not executable or Path(executable).suffix.lower() not in ('.exe', '.com', '.cmd', '.bat'):
            executable = next((found for ext in ('.exe', '.com', '.cmd', '.bat')
                               if (found := shutil.which(argv[0] + ext))), None)
        if not executable:
            print('Windows command not found: ' + argv[0], file=sys.stderr)
            return 127
        argv[0] = executable
        if executable.lower().endswith(('.cmd', '.bat')):
            # PowerShell quotes each argument as a literal; do not build a cmd.exe string.
            ps = '& ' + ' '.join("'" + value.replace("'", "''") + "'" for value in argv)
            return execute({'script': ps, 'cwd': req['cwd']})
    try:
        return subprocess.run(argv, cwd=req['cwd'], stdin=subprocess.DEVNULL).returncode
    except OSError as error:
        print(str(error), file=sys.stderr)
        return 126


def main():
    JOBS.mkdir(exist_ok=True)
    if sys.argv[1] == '--worker':
        job = Path(sys.argv[2])
        request = json.loads(job.read_text(encoding='utf-8'))
        rc = execute(request)
        job.with_suffix('.exit').write_text(str(rc))
        return rc
    req = json.loads(base64.b64decode(sys.argv[1]).decode())
    action = req['action']
    if action == 'exec':
        return execute(req)
    if action == 'check':
        print(json.dumps({'platform': sys.platform, 'user': os.environ.get('USERNAME'),
                          'ffmpeg': shutil.which('ffmpeg'), 'ffprobe': shutil.which('ffprobe'),
                          'node': shutil.which('node'), 'blender': shutil.which('blender'),
                          'shared_directory': CONF['share']}, ensure_ascii=False))
        return 0
    if action == 'ls':
        for path in sorted(JOBS.glob('*.json')):
            meta = json.loads(path.read_text())
            status = path.with_suffix('.exit')
            print(path.stem, 'EXIT=' + status.read_text() if status.exists() else 'RUNNING', 'PID=' + str(meta.get('pid', '?')))
        return 0
    name = req.get('name', '')
    if not isinstance(name, str) or not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_.-]{0,63}', name):
        print('Task name must be 1-64 letters, digits, dots, underscores or hyphens.', file=sys.stderr)
        return 2
    job = JOBS / (name + '.json')
    log = job.with_suffix('.log')
    exitfile = job.with_suffix('.exit')
    if action == 'start':
        if job.exists():
            print('Task name already exists; choose a new name: ' + name, file=sys.stderr)
            return 2
        job.write_text(json.dumps(req), encoding='utf-8')
        with log.open('wb') as output:
            process = subprocess.Popen([sys.executable, '-X', 'utf8', '-u', str(Path(__file__).resolve()), '--worker', str(job)],
                                       stdin=subprocess.DEVNULL, stdout=output, stderr=subprocess.STDOUT,
                                       creationflags=subprocess.DETACHED_PROCESS | subprocess.CREATE_NEW_PROCESS_GROUP | subprocess.CREATE_BREAKAWAY_FROM_JOB)
        req['pid'] = process.pid
        job.write_text(json.dumps(req), encoding='utf-8')
        print('Started ' + name + '. Check: hostrun --wait ' + name + ' -T 30')
        return 0
    if not job.exists():
        print('Unknown task: ' + name, file=sys.stderr)
        return 2
    if action == 'kill':
        if exitfile.exists():
            print('Task already finished: ' + name)
            return 0
        pid = json.loads(job.read_text())['pid']
        rc = subprocess.run(['taskkill.exe', '/PID', str(pid), '/T', '/F']).returncode
        if rc == 0:
            exitfile.write_text('130')
        return rc
    if action == 'wait':
        deadline = time.monotonic() + max(0, min(int(req.get('timeout', 30)), 300))
        while not exitfile.exists() and time.monotonic() < deadline:
            time.sleep(0.25)
    sys.stdout.flush()
    if log.exists():
        sys.stdout.buffer.write(log.read_bytes()[-65536:])
        sys.stdout.buffer.flush()
    if action == 'wait':
        return int(exitfile.read_text()) if exitfile.exists() else 124
    return 0


if __name__ == '__main__':
    sys.exit(main())
