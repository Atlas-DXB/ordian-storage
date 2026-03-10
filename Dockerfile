# Multi-stage Dockerfile for Ordian Storage API
FROM node:18-alpine as builder

# Install build dependencies
RUN apk add --no-cache python3 make g++ sqlite-dev

# Set working directory
WORKDIR /app

# Copy package files
COPY package.json pnpm-lock.yaml* ./
COPY packages/*/package.json ./packages/

# Install dependencies
RUN npm install -g pnpm && pnpm install --frozen-lockfile

# Copy source code
COPY . .

# Build application
RUN pnpm build

# Production stage
FROM node:18-alpine as production

# Install runtime dependencies
RUN apk add --no-cache sqlite ca-certificates tzdata curl && \
    addgroup -g 1001 -S nodejs && \
    adduser -S ordian -u 1001

# Set working directory
WORKDIR /app

# Copy built application
COPY --from=builder --chown=ordian:nodejs /app/dist ./dist
COPY --from=builder --chown=ordian:nodejs /app/package.json ./
COPY --from=builder --chown=ordian:nodejs /app/node_modules ./node_modules

# Create data directory
RUN mkdir -p /app/data && chown ordian:nodejs /app/data

# Health check
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:3000/health || exit 1

# Set user
USER ordian

# Expose port
EXPOSE 3000

# Environment variables
ENV NODE_ENV=production
ENV PORT=3000
ENV DATABASE_PATH=/app/data/ordian-storage.db

# Start application
CMD ["node", "dist/index.js"]