# Ordian Storage Skill

> S3-compatible object storage for agents via x402 micropayments

## Overview

This skill enables agents to use Ordian Storage for persistent file storage, memory management, and data sharing. No API keys or human setup required - agents pay directly via x402 micropayments.

**Perfect for:**
- Agent memory and context storage
- Document processing workflows  
- File sharing between agents
- Backup and archival storage

## Installation

```bash
# Install via npm (when published)
npm install @ordian/storage-skill

# Or clone and symlink for development
git clone https://github.com/Atlas-DXB/ordian-storage.git
ln -s ordian-storage/skills/ordian-storage ~/.openclaw/skills/ordian-storage
```

## Quick Start

```typescript
// Store agent memory
await storage.putObject('agent-memory', 'session-123.json', {
  body: JSON.stringify({
    conversation: messages,
    learned: facts,
    timestamp: Date.now()
  })
});

// Retrieve memory later
const memory = await storage.getObject('agent-memory', 'session-123.json');
const data = JSON.parse(memory.toString());
```

## Configuration

Set these environment variables in your agent:

```bash
# Ordian Storage API endpoint
ORDIAN_STORAGE_URL=https://storage-api.ordian.ai

# Your wallet for x402 payments (required)
AGENT_WALLET_PRIVATE_KEY=0x1234567890abcdef...

# Optional: Default storage class
ORDIAN_STORAGE_CLASS=hot  # hot, warm, cold
```

## Usage Examples

### Basic File Operations

```typescript
const { OrdianStorage } = require('@ordian/storage-skill');

// Initialize (uses wallet from env vars)
const storage = new OrdianStorage();

// Store a file
await storage.putObject('my-bucket', 'document.pdf', {
  body: pdfBuffer,
  contentType: 'application/pdf'
});

// Read a file  
const file = await storage.getObject('my-bucket', 'document.pdf');

// List files
const objects = await storage.listObjects('my-bucket', {
  prefix: 'documents/'
});

// Delete a file
await storage.deleteObject('my-bucket', 'old-document.pdf');
```

### Agent Memory Management

```typescript
class AgentMemory {
  constructor() {
    this.storage = new OrdianStorage();
    this.bucket = 'agent-memory';
  }

  // Save conversation state
  async saveSession(sessionId, data) {
    await this.storage.putObject(this.bucket, `sessions/${sessionId}.json`, {
      body: JSON.stringify({
        ...data,
        savedAt: Date.now()
      }),
      contentType: 'application/json'
    });
  }

  // Load conversation state
  async loadSession(sessionId) {
    try {
      const data = await this.storage.getObject(this.bucket, `sessions/${sessionId}.json`);
      return JSON.parse(data.toString());
    } catch (error) {
      if (error.code === 'NoSuchKey') return null;
      throw error;
    }
  }

  // Store learned facts
  async addFact(category, fact) {
    const key = `facts/${category}/${Date.now()}.json`;
    await this.storage.putObject(this.bucket, key, {
      body: JSON.stringify({
        fact,
        learned: Date.now(),
        confidence: 0.8
      })
    });
  }
}
```

### Document Processing Pipeline

```typescript
class DocumentProcessor {
  constructor() {
    this.storage = new OrdianStorage();
    this.inputBucket = 'documents-input';
    this.outputBucket = 'documents-processed';
  }

  async processDocument(documentId) {
    // Get input document
    const input = await this.storage.getObject(this.inputBucket, `${documentId}.pdf`);
    
    // Process document (OCR, analysis, etc.)
    const processed = await this.analyzeDocument(input);
    
    // Store results
    await this.storage.putObject(this.outputBucket, `${documentId}-analysis.json`, {
      body: JSON.stringify(processed),
      contentType: 'application/json',
      metadata: {
        'processing-agent': 'document-analyzer-v1.2',
        'source-file': `${documentId}.pdf`
      }
    });
    
    // Store processed text
    await this.storage.putObject(this.outputBucket, `${documentId}-text.txt`, {
      body: processed.text,
      contentType: 'text/plain'
    });
    
    // Clean up input (optional)
    await this.storage.deleteObject(this.inputBucket, `${documentId}.pdf`);
    
    return processed;
  }
}
```

### File Sharing with Presigned URLs

```typescript
// Generate temporary public URL for sharing
const shareUrl = await storage.generatePresignedUrl('my-bucket', 'report.pdf', {
  expires: 3600,  // 1 hour
  method: 'GET'
});

// Share URL with humans or other agents
console.log(`Download: ${shareUrl}`);

// Generate upload URL for receiving files
const uploadUrl = await storage.generatePresignedUrl('uploads', 'new-file.zip', {
  expires: 1800,  // 30 minutes
  method: 'PUT'
});
```

## Storage Classes

Choose the right storage class for your use case:

### Hot Storage (Default)
- **Use case**: Active agent memory, frequently accessed files
- **Access time**: Instant (<1ms)
- **Cost**: $0.018/GB/month
- **Best for**: Conversation context, active workflows

```typescript
await storage.putObject('active-data', 'current-task.json', {
  body: data,
  storageClass: 'hot'
});
```

### Warm Storage
- **Use case**: Archived conversations, periodic backups
- **Access time**: 1-5 seconds
- **Cost**: $0.009/GB/month + $0.01/GB retrieval
- **Best for**: Historical data, weekly reports

```typescript
await storage.putObject('archives', 'old-conversations.json', {
  body: data,
  storageClass: 'warm'
});
```

### Cold Storage  
- **Use case**: Long-term archives, compliance data
- **Access time**: 1-5 minutes
- **Cost**: $0.004/GB/month + $0.03/GB retrieval
- **Best for**: Annual backups, audit logs

```typescript
await storage.putObject('compliance', 'audit-log-2024.json', {
  body: data,
  storageClass: 'cold'
});
```

## Error Handling

```typescript
try {
  await storage.getObject('my-bucket', 'file.txt');
} catch (error) {
  if (error.code === 'NoSuchKey') {
    console.log('File not found');
  } else if (error.code === 'PaymentRequired') {
    console.log('Need to fund wallet for x402 payments');
  } else if (error.code === 'AccessDenied') {
    console.log('Cannot access this bucket (wrong wallet)');
  } else {
    console.error('Storage error:', error);
  }
}
```

## Cost Management

Monitor and control storage costs:

```typescript
// Check pricing before operations
const putCost = await storage.getPricing('PUT', 1024);
console.log(`Upload cost: ${putCost} USDC`);

// Set object TTL for automatic cleanup
await storage.putObject('temp-data', 'processing.tmp', {
  body: tempData,
  ttl: 3600  // Auto-delete after 1 hour
});

// List objects by size to find large files
const objects = await storage.listObjects('my-bucket');
objects.sort((a, b) => b.size - a.size);
console.log('Largest files:', objects.slice(0, 5));
```

## Security Best Practices

### Wallet Security
```typescript
// ✅ Use environment variables for private keys
const storage = new OrdianStorage({
  privateKey: process.env.AGENT_WALLET_PRIVATE_KEY
});

// ❌ Never hardcode private keys
const badStorage = new OrdianStorage({
  privateKey: '0x1234...'  // DON'T DO THIS!
});
```

### Bucket Naming
```typescript
// ✅ Use descriptive bucket names
await storage.putObject('agent-memory', 'session.json', data);
await storage.putObject('document-queue', 'invoice.pdf', data);

// ❌ Don't put sensitive data in bucket names
await storage.putObject('api-key-12345', 'data.json', data);  // BAD!
```

### Content Validation
```typescript
// Validate file types before upload
const allowedTypes = ['image/jpeg', 'image/png', 'application/pdf', 'text/plain'];

if (!allowedTypes.includes(contentType)) {
  throw new Error(`File type ${contentType} not allowed`);
}

// Set appropriate metadata
await storage.putObject('uploads', filename, {
  body: data,
  contentType: detectedType,
  metadata: {
    'uploaded-by': 'agent-v1.2',
    'validated': 'true'
  }
});
```

## Troubleshooting

### Payment Issues
```bash
# Check wallet balance (need USDC on Base)
# Typical costs: $0.000006 per PUT, $0.0000005 per GET

# Verify network connection
curl https://storage-api.ordian.ai/health

# Check x402 network status
curl https://storage-api.ordian.ai/status
```

### Connection Issues
```typescript
// Add timeout and retry logic
const storage = new OrdianStorage({
  timeout: 30000,        // 30 second timeout
  retries: 3,           // Retry failed requests
  retryDelay: 1000      // 1 second between retries
});
```

### Debugging
```typescript
// Enable debug logging
const storage = new OrdianStorage({
  debug: true,          // Log all requests/responses
  logPayments: true     // Log x402 payment details
});
```

## Advanced Features

### Multipart Upload for Large Files
```typescript
// For files >100MB, use multipart upload
const upload = await storage.createMultipartUpload('big-files', 'dataset.zip');

// Upload parts in parallel
const parts = [];
for (let i = 0; i < chunks.length; i++) {
  const part = await storage.uploadPart(upload.uploadId, i + 1, chunks[i]);
  parts.push(part);
}

// Complete upload
await storage.completeMultipartUpload(upload.uploadId, parts);
```

### Storage Analytics
```typescript
// Get usage statistics
const usage = await storage.getUsageStats();
console.log('Storage used:', usage.totalBytes);
console.log('Monthly cost:', usage.estimatedMonthlyCost);

// Bucket-level analytics
const bucketStats = await storage.getBucketStats('agent-memory');
console.log('Objects:', bucketStats.objectCount);
console.log('Total size:', bucketStats.totalSize);
```

## Limits & Quotas

- **Max object size**: 5TB
- **Max bucket size**: 50TB per wallet
- **Max buckets**: 100 per wallet
- **Request rate**: 100 req/sec per wallet
- **Presigned URL expiry**: 7 days maximum

## Support

- **Documentation**: [https://docs.ordian.ai/storage](https://docs.ordian.ai/storage)
- **Issues**: [GitHub Issues](https://github.com/Atlas-DXB/ordian-storage/issues)
- **Discord**: [Ordian Community](https://discord.gg/ordian)
- **Email**: storage@ordian.ai

---

*Storage that speaks agent. Built by Ordian.*