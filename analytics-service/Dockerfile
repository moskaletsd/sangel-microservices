FROM node:22-alpine

WORKDIR /app

COPY shared/event-bus/package*.json shared/event-bus/
RUN npm ci --prefix shared/event-bus
COPY shared/event-bus/ shared/event-bus/
RUN npm run build --prefix shared/event-bus && npm prune --omit=dev --prefix shared/event-bus

COPY shared/error-reporting/package*.json shared/error-reporting/
RUN npm ci --omit=dev --prefix shared/error-reporting
COPY shared/error-reporting/index.cjs shared/error-reporting/index.d.ts shared/error-reporting/

WORKDIR /app/analytics-service
COPY analytics-service/package*.json ./
RUN npm ci
COPY analytics-service/tsconfig.json ./
COPY analytics-service/src/ src/
RUN npm run build && npm prune --omit=dev

USER node
EXPOSE 8004
CMD ["node", "dist/index.js"]
