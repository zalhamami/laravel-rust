# syntax=docker/dockerfile:1

# --- Frontend: compile the Inertia + React + Tailwind assets ---
FROM node:24-alpine AS frontend
WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci

COPY vite.config.ts tsconfig.json ./
COPY resources ./resources
RUN npm run build

# --- Backend: build the release binary ---
FROM rust:1.99-alpine AS backend
WORKDIR /app

# The dependency tree is pure Rust: rustls handles TLS and sqlx talks to
# PostgreSQL directly, so no OpenSSL or libpq is needed.
RUN apk add --no-cache musl-dev

COPY Cargo.toml Cargo.lock ./
RUN mkdir -p src \
    && echo 'fn main() {}' > src/main.rs \
    && : > src/lib.rs \
    && cargo build --release \
    && rm -rf src

COPY build.rs ./
COPY src ./src
COPY database ./database
RUN touch src/main.rs && cargo build --release

# --- Runtime: the binary plus the directories it reads while running ---
FROM alpine:3.22 AS runtime
WORKDIR /app

# The scheduler resolves named time zones, which needs the system tz database.
RUN apk add --no-cache tzdata

COPY --from=backend /app/target/release/laravel-rust ./laravel-rust
COPY --from=frontend /app/public/build ./public/build
COPY public/favicon.ico ./public/favicon.ico
COPY resources/views ./resources/views
RUN mkdir -p storage/app storage/logs

ENV APP_ENV=production \
    APP_DEBUG=false \
    APP_URL=http://localhost:8000 \
    SERVER_HOST=0.0.0.0 \
    SERVER_PORT=8000

EXPOSE 8000
CMD ["./laravel-rust"]
