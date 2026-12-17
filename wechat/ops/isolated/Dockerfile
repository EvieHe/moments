# Isolated test image only. Validate/pin the base digest before remote build.
FROM node:24-bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates ffmpeg && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /app /data && chown node:node /app /data
WORKDIR /app
COPY --chown=node:node server ./server
USER node
ENV NODE_ENV=production NODE_OPTIONS=--max-old-space-size=512
EXPOSE 8787
CMD ["node","server/main.cjs"]
