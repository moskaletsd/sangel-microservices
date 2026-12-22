// One iteration issues exactly one HTTP request. Rates therefore map to offered RPS.
export const profiles = {
  smoke: {
    executor: 'shared-iterations', vus: 1, iterations: 8, maxDuration: '50s',
  },
  limited: {
    executor: 'constant-arrival-rate', rate: 6, timeUnit: '1m', duration: '10m',
    preAllocatedVUs: 1, maxVUs: 2,
  },
  load: {
    executor: 'constant-arrival-rate', rate: 10, timeUnit: '1s', duration: '5m',
    preAllocatedVUs: 15, maxVUs: 60,
  },
  stress: {
    executor: 'ramping-arrival-rate', startRate: 2, timeUnit: '1s',
    preAllocatedVUs: 30, maxVUs: 100,
    stages: [
      { duration: '1m', target: 10 },
      { duration: '2m', target: 10 },
      { duration: '1m', target: 20 },
      { duration: '1m', target: 20 },
      { duration: '1m', target: 0 },
    ],
  },
};
