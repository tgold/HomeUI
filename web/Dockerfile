FROM node:24-alpine
WORKDIR /app
COPY server.mjs ./
COPY public/ public/
RUN gzip -c public/homeui.wasm > public/homeui.wasm.gz
ENV WEB_GZIP=on
ENV BIND=0.0.0.0
USER node
EXPOSE 8088
CMD ["node", "server.mjs"]
