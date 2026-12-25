"""Preserve empty arguments when called from Windows PowerShell 5.1."""
import subprocess
import sys

subprocess.run([sys.argv[1], '-q', '-t', 'ed25519', '-N', '', '-f', sys.argv[2]], check=True)
