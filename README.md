# Ordian Storage

> S3-compatible object storage for AI agents — pay-per-use via x402 micropayments

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![TypeScript](https://img.shields.io/badge/TypeScript-007ACC?style=flat&logo=typescript&logoColor=white)](https://www.typescriptlang.org/)

Ordian Storage provides S3-compatible object storage infrastructure specifically designed for AI agents and autonomous systems. No API keys, no credit cards, no human signup required — just pay-per-use via x402 micropayments.

## 🚀 Quick Start

```typescript
import { OrdianStorageClient } from '@ordian/storage-sdk';

// Agent pays directly via x402 - no auth setup required
const storage = new OrdianStorageClient({
  paymentSigner: yourWalletSigner, // viem WalletClient
  baseUrl: 'https://storage-api.ordian.ai'
});

// Create a bucket (automatically scoped to your wallet)
await storage.createBucket('my-agent-data');

// Store files directly
await storage.putObject('my-agent-data', 'context.json', {
  body: JSON.stringify(agentMemory),
  contentType: 'application/json'
});

// Retrieve files
const object = await storage.getObject('my-agent-data', 'context.json');
const data = await object.json();
```

## 🏗 Architecture

```
┌─────────────────┐    ┌──────────────┐    ┌─────────────┐
│                 │    │              │    │             │
│   AI Agent      │───▶│   Express    │───▶│    MinIO    │
│   (x402 signer) │    │   Gateway    │    │   Backend   │
│                 │    │              │    │             │
└─────────────────┘    └──────────────┘    └─────────────┘
                              │
                              ▼
                       ┌─────────────┐
                       │   SQLite    │
                       │  Metadata   │
                       └─────────────┘
```

### Core Components

- **Express API Gateway**: S3-compatible REST API with x402 payment middleware
- **MinIO Backend**: Proven S3-compatible storage engine
- **SQLite Metadata**: Bucket ownership, billing records, usage tracking
- **x402 Integration**: Seamless micropayments via @x402/* libraries

## 📦 What's Included

- **Core API** (`src/`): S3-compatible REST API server
- **TypeScript SDK** (`packages/sdk/`): Developer-friendly client library
- **CLI Tool** (`packages/cli/`): Command-line interface for testing/automation
- **MCP Server** (`packages/mcp/`): Model Context Protocol integration
- **OpenClaw Skill** (`skills/`): Ready-to-use agent integration

## 🎯 Use Cases

### Agent Persistent Memory
```typescript
// Store agent context between sessions
await storage.putObject('agent-memory', `context-${sessionId}.json`, {
  body: JSON.stringify({
    conversation: messages,
    learned: facts,
    timestamp: Date.now()
  })
});
```

### File Processing Workflows
```typescript
// Agents can store processing results
await storage.putObject('processing-queue', 'result.pdf', {
  body: processedDocument,
  metadata: { 
    sourceFile: 'input.docx',
    agent: 'document-processor-v1.2'
  }
});
```

### Cross-Agent Data Sharing
```typescript
// Generate presigned URL for temporary access
const shareUrl = await storage.generatePresignedUrl(
  'shared-datasets', 
  'model-weights.bin',
  3600 // 1 hour expiry
);
```

## 💰 Pricing

Simple, transparent pay-per-use:

| Operation | Price | Notes |
|-----------|-------|-------|
| **Storage** | $0.018/GB/month | Competitive with R2 |
| **PUT/POST** | $6.00/million ops | Upload/create operations |
| **GET/LIST** | $0.50/million ops | Read/list operations |
| **DELETE** | Free | No charge for cleanup |
| **Data Transfer** | Free | No egress charges |

*Pricing in USDC via x402 micropayments. Compare: R2 ($0.015/GB), S3 ($0.023/GB), B2 ($0.005/GB)*

### Why Pay More Than B2?
- **Zero Setup**: No accounts, API keys, or credit cards
- **Instant Access**: Agents start using storage immediately
- **Micropayments**: Pay exactly what you use, when you use it
- **Agent Native**: Built specifically for autonomous systems

## 🔧 Development

### Prerequisites
- Node.js 18+
- Docker & Docker Compose
- x402-compatible wallet (for testing)

### Local Development

```bash
# Clone and install
git clone https://github.com/Atlas-DXB/ordian-storage.git
cd ordian-storage
npm install

# Start local environment (MinIO + API)
docker-compose -f docker/docker-compose.dev.yml up -d

# Run API server
npm run dev

# Test with CLI
npm run cli -- create-bucket test-bucket
npm run cli -- put test-bucket hello.txt "Hello, Ordian!"
```

### Environment Setup

```bash
cp .env.example .env
# Edit .env with your configuration
```

Required environment variables:
- `MINIO_ENDPOINT`: MinIO server URL
- `MINIO_ACCESS_KEY`: MinIO credentials
- `X402_PAYMENT_POINTER`: Payment endpoint
- `PAYMENT_VERIFIER_URL`: x402 verification service

## 🔒 Security

- **Wallet-Scoped Access**: Each wallet can only access its own buckets
- **OFAC Screening**: Blocked wallets cannot use the service  
- **Content Filtering**: No executable files or suspicious content types
- **Size Limits**: Per-object and per-bucket limits to prevent abuse
- **Encryption at Rest**: All data encrypted with AES-256

See [Security Documentation](./docs/SECURITY.md) for detailed threat model.

## 🔗 Integration Points

### Ordian Mail
```typescript
// Store email attachments in Ordian Storage
const attachment = await mail.getAttachment(messageId, attachmentId);
await storage.putObject('mail-attachments', `${messageId}/${attachmentId}`, {
  body: attachment.data
});
```

### Ordian Identity
```typescript
// Store DID documents
await storage.putObject('identity-docs', `did:web:${domain}.json`, {
  body: JSON.stringify(didDocument)
});
```

## 📚 Documentation

- [API Reference](./docs/API.md) - Complete REST API documentation
- [Pricing Model](./docs/PRICING.md) - Detailed pricing and competitive analysis  
- [Security Model](./docs/SECURITY.md) - Security architecture and threat model
- [Development Guide](./CLAUDE.md) - Instructions for AI coding agents

## 🤝 Contributing

This is infrastructure for the AI agent ecosystem. Contributions welcome!

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests if applicable
5. Submit a pull request

## 📄 License

MIT License - see [LICENSE](./LICENSE) file for details.

## 🏢 About Ordian

Ordian is building infrastructure primitives for AI agents, all powered by x402 micropayments. Built by [Munadi AI Solutions](https://ordian.ai), IFZA Freezone Dubai.

**Current Products:**
- ✅ [Ordian Mail](https://mail-api.ordian.ai) - Email for agents
- 🔜 **Ordian Storage** - Object storage for agents  
- 🔜 Ordian DNS - Domain/subdomain management
- 🔜 Ordian Identity - DID:web identity infrastructure

---

*Storage infrastructure that speaks agent.*