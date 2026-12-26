"""Run real quit subprocesses in an isolated save/cache home; require PASS markers."""
import os, pathlib, subprocess, tempfile
project = pathlib.Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='amberwild-quit-') as home:
    env = dict(os.environ)
    for key, folder in [('XDG_DATA_HOME','data'),('XDG_CACHE_HOME','cache'),('XDG_CONFIG_HOME','config')]:
        env[key] = str(pathlib.Path(home) / folder)
        pathlib.Path(env[key]).mkdir()
    for mode in ['menu_cancel','window_cancel','save','discard','failure','retry']:
        result = subprocess.run(['godot','--headless','--path',str(project),'--script','tests/test_quit.gd','--',mode], env=env, capture_output=True, text=True, timeout=60)
        output = result.stdout + result.stderr
        print(output)
        if result.returncode != 0 or f'PASS: quit {mode}' not in output or 'ERROR:' in output:
            raise SystemExit(f'FAILED {mode}: exit {result.returncode}')
print('PASS: all six quit integration scenarios')
