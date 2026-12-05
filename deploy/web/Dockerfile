FROM node:22-alpine AS web_auth
WORKDIR /app
COPY services/web_auth/package.json ./
COPY services/web_auth/src ./src
USER node
EXPOSE 8787
ENV NODE_ENV=production PORT=8787
HEALTHCHECK --interval=30s --timeout=3s CMD wget -qO- http://127.0.0.1:8787/healthz || exit 1
CMD ["node", "src/server.mjs"]
