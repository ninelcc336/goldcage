#!/usr/bin/env python3
"""GoldCage Windows hostrun client. Standard library only."""
import argparse
import base64
import json
import os
from pathlib import Path
import subprocess
import sys

CONFIG = Path.home() / '.config/goldcage-windows-hostrun/config.json'


def main():
    parser = argparse.ArgumentParser(description='Run commands on Windows, using the shared project directory.')
    parser.add_argument('-C', dest='cwd')
    parser.add_argument('-H', action='store_true', help='Use the Windows user home directory')
    parser.add_argument('-d', dest='task', help='Start a named background task')
    actions = parser.add_mutually_exclusive_group()
    actions.add_argument('--check', action='store_true')
    actions.add_argument('--ls', action='store_true')
    actions.add_argument('--log', metavar='TASK')
    actions.add_argument('--wait', metavar='TASK')
    actions.add_argument('--kill', metavar='TASK')
    actions.add_argument('--path', metavar='PATH')
    parser.add_argument('-T', type=int, default=30, help='Wait timeout in seconds; task continues on timeout')
    parser.add_argument('command', nargs=argparse.REMAINDER)
    args = parser.parse_args()
    conf = json.loads(CONFIG.read_text())
    mappings = sorted([(item['linux'], item['windows']) for item in conf['maps']], key=lambda item: len(item[0]), reverse=True)

    def mapped(value, required=False):
        for linux, windows in mappings:
            if value == linux or value.startswith(linux + '/'):
                return windows.rstrip('/\\') + value[len(linux):].replace('/', '\\')
        if required:
            parser.error('Directory is not shared with Windows. Use /workspace/code, -C, or -H.')
        return value

    if args.path:
        print(mapped(args.path, required=True))
        return 0
    req = {'action': 'exec'}
    for action in ('check', 'ls', 'log', 'wait', 'kill'):
        if getattr(args, action):
            req = {'action': action, 'name': getattr(args, action), 'timeout': args.T}
            break
    if req['action'] == 'exec':
        command = args.command
        if command[:1] == ['--']:
            command = command[1:]
        if not command:
            parser.error('Missing command. Example: hostrun -C /workspace/code ffmpeg -version')
        req['cwd'] = conf['home'] if args.H else mapped(os.path.abspath(args.cwd or os.getcwd()), required=True)
        if len(command) == 1:
            script = command[0]
            for linux, windows in mappings:
                script = script.replace(linux, windows.replace('\\', '/'))
            req['script'] = script
        else:
            req['argv'] = [mapped(arg) if not arg.startswith('-') else
                           arg.split('=', 1)[0] + '=' + mapped(arg.split('=', 1)[1])
                           if '=' in arg else arg for arg in command]
        if args.task:
            req['action'] = 'start'
            req['name'] = args.task
    payload = base64.b64encode(json.dumps(req, ensure_ascii=False).encode()).decode()
    quote = lambda value: "'" + value.replace("'", "''") + "'"
    script = '& ' + quote(conf['python']) + ' -X utf8 ' + quote(conf['dispatcher']) + ' ' + quote(payload) + '; exit $LASTEXITCODE'
    encoded = base64.b64encode(script.encode('utf-16-le')).decode()
    ssh = ['ssh', '-4', '-p', str(conf['port']), '-i', conf['identity'],
           '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=5', '-o', 'StrictHostKeyChecking=yes',
           '-o', 'UserKnownHostsFile=' + conf['known_hosts'], '-o', 'ServerAliveInterval=15',
           conf['user'] + '@host.docker.internal',
           'powershell.exe -NoLogo -NoProfile -NonInteractive -EncodedCommand ' + encoded]
    result = subprocess.run(ssh)
    if result.returncode == 255:
        print('Windows connection unavailable. Start Docker and double-click Enable-HostRun.bat on Windows.', file=sys.stderr)
    return result.returncode


if __name__ == '__main__':
    sys.exit(main())
