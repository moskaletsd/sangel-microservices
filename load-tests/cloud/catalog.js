import http from 'k6/http';
import { check } from 'k6';

export const options = {
  scenarios: { catalog: {
    executor: 'ramping-arrival-rate', startRate: 10, timeUnit: '1s',
    preAllocatedVUs: 8, maxVUs: 20,
    stages: [{duration:'20s',target:10},{duration:'20s',target:50},
      {duration:'100s',target:50},{duration:'10s',target:0}],
  }},
  noConnectionReuse: true,
  summaryTrendStats: ['avg','p(95)','p(99)','max'],
  thresholds: {
    checks: [{threshold:'rate>0.99',abortOnFail:true,delayAbortEval:'10s'}],
    http_req_duration: ['p(95)<500','p(99)<1000'],
    dropped_iterations: ['count==0'],
  },
};
export default function () {
  const r = http.get('http://company-service:8002/api/v1/categories', {timeout:'3s', redirects:0});
  const ok = check(r, {'200 and data array': v => {
    try { return v.status === 200 && Array.isArray(v.json('data')); } catch (_) { return false; }
  }});
  console.log([Date.now(), r.timings.duration, Number(!ok)].join(','));
}
