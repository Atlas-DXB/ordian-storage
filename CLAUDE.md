# CLAUDE.md - Development Instructions for AI Coding Agents

> **You are building Ordian Storage**: S3-compatible object storage for AI agents with x402 micropayments

## 🎯 What You're Building

This is **infrastructure software** that will be used by thousands of AI agents. Build it like production infrastructure:
- **Reliability**: Agents depend on this for memory and workflows
- **Performance**: Sub-100ms API response times target
- **Security**: Handle money and sensitive agent data
- **Compatibility**: Must work exactly like S3 for existing tools

## 🏗 Architecture Overview

```
┌─────────────────┐    ┌──────────────┐    ┌─────────────┐
│   S3 API        │───▶│   Express    │───▶│    MinIO    │
│   Requests      │    │   Gateway    │    │   Backend   │
└─────────────────┘    └──────────────┘    └─────────────┘
                              │
                              ▼
                       ┌─────────────┐
                       │   SQLite    │
                       │  Metadata   │
                       └─────────────┘
```

### Request Flow
1. **S3 API Request** → Express server with x402 payment
2. **Payment Verification** → Check x402 signature and amount  
3. **Authorization** → Verify wallet owns target bucket
4. **MinIO Operation** → Actual storage operation
5. **Metadata Update** → Log usage for billing
6. **S3 Response** → Return standard S3 response format

## 📂 Project Structure

```
ordian-storage/
├── src/
│   ├── api/           # S3-compatible API routes
│   │   ├── buckets.ts # Bucket operations (list, create, delete)
│   │   ├── objects.ts # Object operations (put, get, list, delete)
│   │   └── presigned.ts # Presigned URL generation
│   ├── db/           
│   │   ├── schema.sql # SQLite database schema
│   │   ├── queries.ts # Database query functions
│   │   └── migrations.ts # Schema migration system
│   ├── middleware/    
│   │   ├── x402.ts    # x402 payment verification
│   │   ├── auth.ts    # Wallet-based authentication
│   │   ├── cors.ts    # CORS configuration
│   │   └── logging.ts # Request/response logging
│   ├── payment/       
│   │   ├── verifier.ts # x402 payment verification
│   │   ├── pricing.ts  # Operation pricing calculator
│   │   └── types.ts    # Payment-related types
│   ├── storage/       # MinIO integration layer
│   │   ├── client.ts  # MinIO client wrapper
│   │   ├── buckets.ts # Bucket operations
│   │   ├── objects.ts # Object operations
│   │   └── utils.ts   # Storage utilities
│   └── index.ts       # Main application entry point
├── packages/
│   ├── sdk/           # TypeScript SDK
│   │   ├── src/
│   │   │   ├── client.ts      # Main SDK client
│   │   │   ├── operations.ts  # S3 operations
│   │   │   ├── payment.ts     # x402 integration
│   │   │   └── types.ts       # TypeScript interfaces
│   │   └── package.json
│   ├── cli/           # Command-line tool
│   │   ├── src/
│   │   │   ├── commands/      # CLI commands
│   │   │   │   ├── bucket.ts  # Bucket management
│   │   │   │   └── object.ts  # Object management
│   │   │   ├── config.ts      # CLI configuration
│   │   │   └── index.ts       # CLI entry point
│   │   └── package.json
│   └── mcp/           # MCP server
│       ├── src/
│       │   ├── server.ts      # MCP protocol server
│       │   ├── tools.ts       # Storage tools for MCP
│       │   └── types.ts       # MCP-specific types
│       └── package.json
├── skills/ordian-storage/     # OpenClaw skill
│   └── SKILL.md              # Skill documentation
├── tests/             # Test suite
├── docker/           # Docker configurations
│   └── docker-compose.dev.yml # Local development environment
├── docs/             # Documentation
│   ├── API.md        # REST API reference
│   ├── PRICING.md    # Pricing model details
│   └── SECURITY.md   # Security architecture
├── .env.example      # Environment configuration template
├── openapi.yaml      # OpenAPI specification
├── package.json      # Node.js dependencies
├── tsconfig.json     # TypeScript configuration
└── vitest.config.ts  # Test configuration
```

## 🚀 Implementation Priority

### Phase 1: Core API (Week 1-2)
**Goal**: Basic S3 operations working locally

1. **Project Setup**
   ```bash
   # Initialize package.json with these dependencies
   npm init -y
   npm install express cors helmet compression pino
   npm install better-sqlite3 zod
   npm install minio @aws-sdk/client-s3
   npm install @x402/core @x402/fetch @x402/evm viem
   npm install -D @types/node typescript vitest tsx nodemon
   ```

2. **Database Schema** (`src/db/schema.sql`)
   ```sql
   -- See VISION.md for complete schema
   CREATE TABLE buckets (
     wallet_address TEXT NOT NULL,
     bucket_name TEXT NOT NULL,
     created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
     storage_class TEXT DEFAULT 'hot',
     PRIMARY KEY(wallet_address, bucket_name)
   );
   
   CREATE TABLE objects (
     wallet_address TEXT,
     bucket_name TEXT,
     object_key TEXT,
     size_bytes INTEGER,
     content_type TEXT,
     created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
     storage_class TEXT DEFAULT 'hot',
     PRIMARY KEY(wallet_address, bucket_name, object_key)
   );
   
   CREATE TABLE usage_logs (
     wallet_address TEXT,
     operation_type TEXT, -- PUT, GET, LIST, DELETE
     bucket_name TEXT,
     x402_tx_hash TEXT,
     amount_usdc DECIMAL(18,6),
     timestamp DATETIME DEFAULT CURRENT_TIMESTAMP
   );
   ```

3. **MinIO Integration** (`src/storage/client.ts`)
   ```typescript
   import * as Minio from 'minio';
   
   export class StorageClient {
     private minio: Minio.Client;
     
     constructor(config: MinioConfig) {
       this.minio = new Minio.Client({
         endPoint: config.endpoint,
         accessKey: config.accessKey,
         secretKey: config.secretKey,
         useSSL: config.useSSL
       });
     }
     
     // Wallet-scoped bucket names
     private scopedBucketName(walletAddress: string, bucketName: string): string {
       return `${walletAddress.toLowerCase()}-${bucketName}`;
     }
     
     async putObject(walletAddress: string, bucket: string, key: string, data: Buffer, metadata?: Record<string, string>) {
       const scopedBucket = this.scopedBucketName(walletAddress, bucket);
       await this.ensureBucketExists(scopedBucket);
       return this.minio.putObject(scopedBucket, key, data, undefined, metadata);
     }
     
     // ... implement other S3 operations
   }
   ```

4. **x402 Payment Middleware** (`src/middleware/x402.ts`)
   ```typescript
   import { X402PaymentVerifier } from '@x402/core';
   
   export function x402Middleware(options: X402Options) {
     return async (req: Request, res: Response, next: NextFunction) => {
       try {
         const paymentHeader = req.headers['x-payment'];
         if (!paymentHeader) {
           return res.status(402).json({ error: 'Payment required' });
         }
         
         // Calculate operation cost based on request
         const cost = calculateOperationCost(req);
         
         // Verify x402 payment
         const verified = await verifyPayment(paymentHeader, cost);
         if (!verified) {
           return res.status(402).json({ error: 'Invalid payment' });
         }
         
         req.walletAddress = verified.walletAddress;
         req.payment = verified;
         next();
       } catch (error) {
         res.status(402).json({ error: 'Payment verification failed' });
       }
     };
   }
   ```

5. **S3 API Routes** (`src/api/objects.ts`)
   ```typescript
   // PUT /{bucket}/{key}
   router.put('/:bucket/:key', async (req, res) => {
     const { bucket, key } = req.params;
     const walletAddress = req.walletAddress;
     
     try {
       // Store object in MinIO
       await storage.putObject(walletAddress, bucket, key, req.body, {
         'Content-Type': req.headers['content-type'] || 'application/octet-stream'
       });
       
       // Log usage for billing
       await db.logUsage({
         walletAddress,
         operationType: 'PUT',
         bucketName: bucket,
         objectKey: key,
         bytesTransferred: Buffer.byteLength(req.body),
         x402TxHash: req.payment.txHash,
         amountUsdc: req.payment.amount
       });
       
       res.status(200).json({ success: true });
     } catch (error) {
       res.status(500).json({ error: error.message });
     }
   });
   ```

### Phase 2: SDK & CLI (Week 3)
**Goal**: Agents can use TypeScript SDK and humans can use CLI

1. **TypeScript SDK** (`packages/sdk/src/client.ts`)
   ```typescript
   import { WalletClient } from 'viem';
   import { X402Signer } from '@x402/evm';
   
   export class OrdianStorageClient {
     private baseUrl: string;
     private signer: X402Signer;
     
     constructor(options: {
       baseUrl: string;
       paymentSigner: WalletClient;
     }) {
       this.baseUrl = options.baseUrl;
       this.signer = new X402Signer(options.paymentSigner);
     }
     
     async putObject(bucket: string, key: string, data: Buffer | string, options?: PutObjectOptions) {
       const cost = await this.calculateCost('PUT', Buffer.byteLength(data));
       const payment = await this.signer.signPayment(this.baseUrl, cost);
       
       const response = await fetch(`${this.baseUrl}/${bucket}/${key}`, {
         method: 'PUT',
         headers: {
           'X-Payment': payment.signature,
           'Content-Type': options?.contentType || 'application/octet-stream'
         },
         body: data
       });
       
       if (!response.ok) throw new Error(`PUT failed: ${response.statusText}`);
       return response.json();
     }
   }
   ```

2. **CLI Tool** (`packages/cli/src/commands/object.ts`)
   ```typescript
   import { Command } from 'commander';
   import { OrdianStorageClient } from '@ordian/storage-sdk';
   
   export const objectCommand = new Command('object')
     .description('Object operations');
   
   objectCommand
     .command('put <bucket> <key> <file>')
     .description('Upload file to bucket')
     .action(async (bucket, key, filePath) => {
       const config = loadConfig();
       const client = new OrdianStorageClient(config);
       
       const data = await fs.readFile(filePath);
       await client.putObject(bucket, key, data);
       console.log(`Uploaded ${filePath} to ${bucket}/${key}`);
     });
   ```

### Phase 3: Production Deployment (Week 4)
**Goal**: Live API that agents can actually use

1. **Docker Configuration** (`docker/docker-compose.dev.yml`)
   ```yaml
   services:
     minio:
       image: minio/minio:latest
       command: server /data --console-address ":9001"
       ports:
         - "9000:9000"
         - "9001:9001"
       environment:
         MINIO_ACCESS_KEY: ordian-dev
         MINIO_SECRET_KEY: ordian-dev-secret
       volumes:
         - minio_data:/data
     
     api:
       build: .
       ports:
         - "3000:3000"
       environment:
         MINIO_ENDPOINT: minio:9000
         MINIO_ACCESS_KEY: ordian-dev
         MINIO_SECRET_KEY: ordian-dev-secret
       depends_on:
         - minio
   ```

2. **Production Dockerfile**
   ```dockerfile
   FROM node:18-alpine
   WORKDIR /app
   COPY package*.json ./
   RUN npm ci --only=production
   COPY dist ./dist
   EXPOSE 3000
   CMD ["node", "dist/index.js"]
   ```

3. **Monitoring & Logging**
   - Pino structured logging
   - Health check endpoints
   - Metrics for Prometheus
   - Error tracking with Sentry

## 🔧 Key Implementation Details

### S3 API Compatibility

**Critical**: Must work with existing S3 SDKs and tools. Focus on these operations first:

1. **PUT Object** - Store files
2. **GET Object** - Retrieve files  
3. **LIST Objects** - Browse bucket contents
4. **DELETE Object** - Remove files
5. **HEAD Object** - Get metadata only

**S3 Response Format Example**:
```xml
<?xml version="1.0" encoding="UTF-8"?>
<ListBucketResult xmlns="http://s3.amazonaws.com/doc/2006-03-01/">
    <Name>example-bucket</Name>
    <Prefix></Prefix>
    <Marker></Marker>
    <MaxKeys>1000</MaxKeys>
    <IsTruncated>false</IsTruncated>
    <Contents>
        <Key>hello.txt</Key>
        <LastModified>2026-03-10T19:00:00.000Z</LastModified>
        <ETag>"d41d8cd98f00b204e9800998ecf8427e"</ETag>
        <Size>13</Size>
        <StorageClass>STANDARD</StorageClass>
    </Contents>
</ListBucketResult>
```

### x402 Payment Integration

**Payment Verification Flow**:
1. Agent calculates operation cost via `/pricing` endpoint
2. Agent signs x402 payment with exact amount
3. Request includes `X-Payment` header with signature
4. Server verifies payment on Base mainnet
5. Operation executes only if payment is valid

**Pricing Calculator** (`src/payment/pricing.ts`):
```typescript
export function calculateOperationCost(operation: string, bytes: number = 0): number {
  const prices = {
    PUT: 6.00 / 1_000_000,     // $6 per million operations
    GET: 0.50 / 1_000_000,     // $0.50 per million operations
    LIST: 1.00 / 1_000_000,    // $1 per million operations
    DELETE: 0,                  // Free
    STORAGE_MONTH: 0.018 / (1024 ** 3), // $0.018 per GB per month
  };
  
  return prices[operation] || 0;
}
```

### Wallet-Based Access Control

**Bucket Scoping**:
- Wallet `0x1234...` can only access buckets prefixed with `0x1234...`
- MinIO bucket names: `{walletAddress}-{bucketName}`
- Prevents cross-wallet data access
- Presigned URLs are the only way to share data

**Authentication** (`src/middleware/auth.ts`):
```typescript
export function extractWalletFromPayment(paymentHeader: string): string {
  // Verify x402 signature and extract wallet address
  const payment = X402.verify(paymentHeader);
  return payment.walletAddress;
}
```

## 🧪 Testing Strategy

### Unit Tests
- Payment verification logic
- Pricing calculations  
- Bucket name scoping
- Database operations

### Integration Tests
- Full S3 API compatibility
- MinIO backend operations
- x402 payment flow end-to-end
- Error handling and edge cases

### Load Testing  
- 1000+ concurrent agents
- Large file uploads/downloads
- Payment processing under load
- Database performance

## 📊 Monitoring & Observability

### Metrics to Track
- API response times (p50, p95, p99)
- Payment verification latency
- MinIO operation success rates
- Storage growth per wallet
- Revenue per operation type

### Logging Requirements
- All API requests/responses
- Payment verification results
- Storage operations and errors
- Unusual access patterns

### Alerts
- Payment verification failures
- MinIO storage errors
- Database connection issues
- Unusual traffic spikes

## 🚨 Critical Security Requirements

### Payment Security
- **Never** execute operations without valid payment
- Verify payment amount matches operation cost exactly
- Check payment hasn't been used before (replay protection)
- Monitor for payment fraud patterns

### Access Control
- Wallet can only access its own buckets
- Validate bucket ownership on every operation
- Sanitize bucket names to prevent path traversal
- Rate limiting per wallet address

### Data Protection
- Encrypt sensitive data in database
- Secure MinIO credentials and access
- Audit log all data access
- GDPR compliance for EU agents

## 🔄 Operations & Maintenance

### Database Migrations
```typescript
// src/db/migrations/001_initial_schema.ts
export async function up(db: Database) {
  await db.exec(`
    CREATE TABLE buckets (
      wallet_address TEXT NOT NULL,
      bucket_name TEXT NOT NULL,
      created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
      PRIMARY KEY(wallet_address, bucket_name)
    );
  `);
}
```

### Backup Strategy
- Continuous MinIO data backup
- Daily SQLite database snapshots  
- Point-in-time recovery capability
- Cross-region backup replication

### Scaling Considerations
- Horizontal scaling with load balancers
- Database sharding by wallet address
- MinIO cluster for storage scaling
- CDN for global object access

## ✅ Definition of Done

For each feature, ensure:
- [ ] S3 API compatibility verified with AWS SDK
- [ ] x402 payment integration working
- [ ] Unit tests with 80%+ coverage
- [ ] Integration test passing
- [ ] Security review completed
- [ ] Performance benchmarks met
- [ ] Documentation updated
- [ ] Error handling implemented
- [ ] Monitoring/logging added

## 🎯 Success Criteria

**Technical Goals:**
- Sub-100ms API response times
- 99.9% uptime SLA
- S3 SDK compatibility verified
- Secure payment processing

**Business Goals:**
- First agent integration within 2 weeks
- 10+ active agent wallets within 1 month
- $1000+ monthly payment volume within 3 months

---

**Remember**: This is infrastructure that agents will depend on for memory, workflows, and collaboration. Build it like the critical infrastructure it is — reliable, secure, and performant.

*Build the storage layer that enables truly autonomous AI agents.*