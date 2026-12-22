"""Import local k6 logs and Kubernetes Metrics API snapshots into local Prometheus."""
import collections
import datetime
import json
import pathlib
import re
import struct
import sys
import urllib.request

root = pathlib.Path(sys.argv[1])
# Optional lower boundary for appending new samples to the same Prometheus.
since = int(sys.argv[2]) if len(sys.argv) > 2 else 0
series = collections.defaultdict(dict)


def add(metric, label, timestamp, value):
    if timestamp > since:
        series[metric, label][timestamp] = value


def percentile(values, p):
    values = sorted(values)
    index = (len(values)-1)*p
    i = int(index)
    return values[i] + (values[min(i+1, len(values)-1)]-values[i])*(index-i)


for phase in ('before', 'after'):
    path = root / (phase + '.log')
    if not path.exists():
        continue
    buckets = collections.defaultdict(list)
    for line in path.read_text().splitlines():
        if re.fullmatch(r'\d{13},[\d.e+-]+,[01]', line):
            ts, latency, error = line.split(',')
            buckets[int(ts)//5000*5000].append((float(latency), int(error)))
    for ts, rows in buckets.items():
        durations, errors = zip(*rows)
        add('rps', phase, ts, len(rows)/5)
        add('errors', phase, ts, 100*sum(errors)/len(rows))
        for p in (95, 99):
            add('p'+str(p), phase, ts, percentile(durations, p/100))

for snapshot in (root / 'metrics').read_text().splitlines():
    pods = json.loads(snapshot)
    for date, name, cpu, memory in pods:
        ts = int(datetime.datetime.fromisoformat(date.replace('Z','+00:00')).timestamp()*1000)
        add('cpu', name, ts, int(cpu.removesuffix('n'))/1e6)
        add('memory', name, ts, int(memory.removesuffix('Ki'))/1024)

for line in (root / 'scale').read_text().splitlines():
    ts, ready, desired = json.loads(line)
    add('replicas', 'ready', ts*1000, ready or 0)
    add('replicas', 'desired', ts*1000, desired)


# Protobuf WriteRequest with literal-only Snappy blocks. No third-party dependencies.
def varint(n):
    return bytes([n]) if n < 128 else bytes([128 | (n & 127)]) + varint(n >> 7)


def field(n, data):
    return varint(n*8+2) + varint(len(data)) + data


def tag(name, value):
    return field(1, field(1, name.encode()) + field(2, value.encode()))


payload = bytearray()
for (metric, label), points in series.items():
    samples = b''.join(field(2, b'\x09'+struct.pack('<d', value)+b'\x10'+varint(ts))
                       for ts, value in sorted(points.items()))
    payload.extend(field(1, tag('__name__', 'catalog_'+metric)+tag('source', label)+samples))
    print(metric, label, len(points), round(max(points.values()), 2))

if not payload:
    sys.exit('No new samples')
data = bytearray(varint(len(payload)))
for i in range(0, len(payload), 32768):
    block = payload[i:i+32768]
    data.extend(b'\xf4'+struct.pack('<H', len(block)-1)+block)
req = urllib.request.Request('http://127.0.0.1:19090/api/v1/write', bytes(data), {
    'Content-Encoding': 'snappy', 'Content-Type': 'application/x-protobuf',
    'X-Prometheus-Remote-Write-Version': '0.1.0'})
print(urllib.request.urlopen(req, timeout=10).status)
