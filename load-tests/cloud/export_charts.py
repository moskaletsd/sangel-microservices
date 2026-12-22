"""Export the lab interval from Grafana's Prometheus data source as standalone SVG."""
import json
import sys
import urllib.parse
import urllib.request

start, end = map(int, sys.argv[1:3])
url = 'http://127.0.0.1:13009/api/datasources/proxy/uid/sangel8/api/v1/query_range?'
charts = [('Запросы в секунду', 'rps', 60), ('Время ответа, мс', 'p95 p99', 60),
          ('CPU на под, мCPU', 'cpu', 90), ('Память на под, МиБ', 'memory', 60),
          ('Реплики', 'replicas', 6), ('Ошибки, %', 'errors', 1)]
svg = ['<svg xmlns="http://www.w3.org/2000/svg" width="1000" height="820" viewBox="0 0 1000 820">',
       '<rect width="100%" height="100%" fill="#101826"/>',
       '<g font-family="Arial,sans-serif" fill="#ecf1f8" font-size="15">',
       '<text x="40" y="38" font-size="23">Sangel  /  company-service   ·   22.12.2026   ·   МСК</text>']
palette = ['#66d6ba','#ffc465','#8daaff','#db87ea','#ff8686','#91cbff','#f2d394','#a1eaac']


def clock(t):
    return f'{(t//3600+3)%24:02}:{t//60%60:02}'


for i, (title, names, ceiling) in enumerate(charts):
    x, y = 60 + (i % 2)*490, 112 + (i//2)*243
    svg.append(f'<text x="{x}" y="{y-30}" font-size="18">{title}</text>')
    for v in (0, ceiling/2, ceiling):
        h = y + 145*(1-v/ceiling)
        svg.append(f'<path d="M{x} {h}h410" stroke="#394a5d"/><text x="{x-9}" y="{h+5}" text-anchor="end">{v:g}</text>')
    for t in range((start+119)//120*120, end, 120):
        svg.append(f'<text x="{x+(t-start)*410/(end-start)}" y="{y+165}" text-anchor="middle" font-size="12">{clock(t)}</text>')
    curves = []
    for metric in names.split():
        span = 75 if metric in ('cpu','memory') else 30 if metric=='replicas' else 5
        params = dict(query=f'last_over_time(catalog_{metric}[{span}s])',start=start,end=end,step=5)
        with urllib.request.urlopen(url+urllib.parse.urlencode(params),timeout=10) as response:
            rows = json.load(response)['data']['result']
        assert rows, metric
        for row in rows:
            label = metric if len(names.split())>1 else row['metric']['source']
            curves.append((label,row['values']))
    for j,(label, points) in enumerate(curves):
        color = palette[j % len(palette)]
        line = []
        prev = None
        for t, value in points:
            op = 'M' if prev is None or t-prev>5 else 'L'
            line.append(f'{op}{x+(t-start)*410/(end-start):.1f} {y+145*(1-float(value)/ceiling):.1f}')
            prev = t
        dash = 'stroke-dasharray="4 4"' if label=='ready' else ''
        svg.append(f'<path d="{" ".join(line)}" stroke="{color}" stroke-width="2.3" fill="none" {dash}/>')
        if len(curves)<=2:
            svg.append(f'<text x="{x+100*j}" y="{y+187}" fill="{color}">{label}</text>')
    if len(curves)>2:
        svg.append(f'<text x="{x}" y="{y+187}">Каждая линия соответствует одному поду</text>')
print(''.join(svg)+'</g></svg>')
