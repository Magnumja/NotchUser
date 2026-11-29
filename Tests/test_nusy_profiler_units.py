#!/usr/bin/env python3
"""Validate sampling units against getrusage so percentages are not Mach tick fractions."""
from pathlib import Path
import json,subprocess,tempfile
root=Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory(prefix='nusy-profiler-') as tmp:
 exe=Path(tmp)/'profiler'
 subprocess.run(['clang','-O2','-fobjc-arc','-framework','Foundation','-framework','IOKit',str(root/'Tools/profile_nusy_resources.m'),'-o',str(exe)],check=True)
 result=subprocess.run([str(exe),'--self-check'],capture_output=True,text=True,check=True)
 row=json.loads(result.stdout)
 assert row['getrusageSeconds'] > 0.05
 assert abs(row['getrusageSeconds']-row['convertedProcSeconds']) < 0.01
print('PASS: Mach CPU counters agree with getrusage seconds; no privileged tools required')
