import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SCRIPT = str(Path(__file__).resolve().parents[1] / 'bin/rex-resume')


class RecoveryTest(unittest.TestCase):
    def test_record_resume_and_isolation(self):
        with tempfile.TemporaryDirectory() as directory:
            env = dict(os.environ, REX_RESUME_DIR=directory, REX_SESSION='session:test',
                       REX_BLOCK='block:first', REX_RESUME_AGENT='codex')
            env.pop('REX_RESUME_AGENT_PID', None)
            env.pop('CODEX_THREAD_ID', None)
            def run(*args, data=''):
                return subprocess.run([SCRIPT, *args], input=data, env=env, text=True, capture_output=True)
            ref = "session'; touch /tmp/not-executed; '"
            self.assertEqual(run('record', data=json.dumps({'session_id': ref})).returncode, 0)
            result = run('resume')
            self.assertEqual(result.returncode, 0, result.stderr)
            import shlex
            self.assertTrue(result.stdout.strip().endswith(shlex.join(['codex', 'resume', ref])))
            self.assertIsNone(json.loads(run('list').stdout)['pid'])
            self.assertNotEqual(run('record').returncode, 0)
            self.assertEqual(run('resume').stdout, result.stdout)
            env['REX_BLOCK'] = 'block:second'
            self.assertEqual(run('record', data='{"session_id":"second"}').returncode, 0)
            self.assertEqual(len(run('list').stdout.splitlines()), 2)
            self.assertEqual(run('resume', 'block:first').stdout, result.stdout)


if __name__ == '__main__':
    unittest.main()
