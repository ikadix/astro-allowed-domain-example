FROM node:22-alpine

RUN corepack enable

WORKDIR /app

COPY package.json ./
RUN pnpm install

COPY . .

EXPOSE 4321

CMD ["pnpm", "dev"]
