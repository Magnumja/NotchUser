#!/usr/bin/env python3
"""Summarize read-only samples. 100% CPU = one logical core; GPU is system-wide."""
import argparse
import json
import statistics
from pathlib import Path


def summarize(path, skip_seconds=0):
    rows = [json.loads(line) for line in Path(path).read_text().splitlines() if line.strip()]
    start = rows[0]['monotonic'] + skip_seconds
    rows = [row for row in rows if row['monotonic'] >= start]
    if len(rows) < 2:
        raise ValueError('At least two samples are required')
    duration = rows[-1]['monotonic'] - rows[0]['monotonic']
    previous, processes = {}, {}
    for row in rows:
        for process in row['processes']:
            if not process.get('accessible') or 'cpuNS' not in process:
                continue
            key = (process['pid'], process.get('start'))
            stamp = process.get('counterMonotonic', row['monotonic'])
            result = processes.setdefault(key, dict(name=process['name'], pid=process['pid'], kind=process.get('kind'),
                cpuSeconds=0, peakOneCorePercent=0, residentBytesMax=None, footprintBytesMax=None,
                cpuSource=process.get('cpuSource', 'Mach ticks converted with mach_timebase_info')))
            for field in ['residentBytes', 'footprintBytes']:
                if field in process:
                    result[field+'Max'] = max(result[field+'Max'] or 0, process[field])
            if key in previous:
                old, old_stamp = previous[key]
                delta, elapsed = process['cpuNS'] - old['cpuNS'], stamp - old_stamp
                if elapsed > 0 and delta >= 0:
                    result['cpuSeconds'] += delta / 1e9
                    result['peakOneCorePercent'] = max(result['peakOneCorePercent'], delta / 1e9 / elapsed * 100)
            previous[key] = process, stamp
    by_name = {}
    for process in processes.values():
        entry = by_name.setdefault(process['name'], dict(cpuSeconds=0, peakSingleProcessOneCorePercent=0,
            residentBytesMax=None, footprintBytesMax=None, kind=process['kind']))
        entry['cpuSeconds'] += process['cpuSeconds']
        entry['peakSingleProcessOneCorePercent'] = max(entry['peakSingleProcessOneCorePercent'], process['peakOneCorePercent'])
        for field in ['residentBytesMax', 'footprintBytesMax']:
            if process[field] is not None:
                entry[field] = max(entry[field] or 0, process[field])
    for entry in by_name.values():
        entry['meanOneCorePercent'] = entry['cpuSeconds'] / duration * 100
    gpu = [row['gpu']['Device Utilization %'] for row in rows if 'Device Utilization %' in row.get('gpu', {})]
    return dict(file=str(path), seconds=duration, samples=len(rows), processes=by_name,
        gpuSystemPercent=dict(mean=statistics.mean(gpu), minimum=min(gpu), maximum=max(gpu)) if gpu else None,
        limits='GPU includes all applications. Shared OS services cannot be attributed exclusively. Peak CPU intervals differ by source (250 ms native, about 1 s protected services).')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('profiles', nargs='+')
    parser.add_argument('--skip-seconds', type=float, default=0)
    args = parser.parse_args()
    print(json.dumps([summarize(path, args.skip_seconds) for path in args.profiles], ensure_ascii=False, indent=2))
