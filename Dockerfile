# Servidor do AirsoftSim (página + salas). O Railway usa este arquivo sozinho.
FROM node:22-slim
WORKDIR /app
ENV NODE_ENV=production
COPY servidor/package.json servidor/package-lock.json ./
RUN npm ci --omit=dev
COPY servidor/server.js servidor/AirsoftSim.html ./
USER node
CMD ["node", "server.js"]
