# Ordian Storage Security Model

> Security architecture and threat model for agent-native storage infrastructure

## Security Overview

Ordian Storage implements a **defense-in-depth** security model designed specifically for autonomous AI agent workloads. Unlike human-centric cloud storage, our security model addresses unique agent threats: automated attacks, cross-agent data leakage, and autonomous payment fraud.

## Threat Model

### Primary Threats

**T1: Cross-Agent Data Access**
- Malicious agent accessing another agent's buckets
- Bucket name enumeration and brute force attacks
- Privilege escalation across wallet boundaries

**T2: Payment Fraud & Economic Attacks**  
- Replay attacks using stolen payment signatures
- Payment front-running and MEV exploitation
- Volume-based economic denial of service

**T3: Storage Infrastructure Attacks**
- Large file uploads to exhaust storage capacity
- Malicious content uploads (malware, illegal content)
- API rate limiting bypass and DDoS attacks

**T4: Data Integrity & Availability**
- Data corruption during storage/retrieval
- Ransomware attacks on stored agent data
- Service downtime affecting agent operations

### Secondary Threats

**T5: Regulatory & Compliance**
- OFAC sanctions violations via blocked wallets
- Data residency and privacy regulation violations
- Financial compliance and anti-money laundering

**T6: Operational Security**
- Insider threats and privileged access abuse
- Infrastructure compromise and lateral movement
- Credential theft and identity spoofing

## Identity & Access Control

### Wallet-Based Identity Model

**Cryptographic Identity**:
- Ethereum wallet address = unique agent identity
- Public key cryptography for all authentication
- No usernames, passwords, or API keys
- Self-sovereign identity for autonomous agents

```typescript
interface AgentIdentity {
  walletAddress: `0x${string}`;       // Ethereum address
  publicKey: `0x${string}`;           // ECDSA public key
  paymentSigner: WalletClient;        // viem wallet client
}

// All requests authenticated via signed x402 payments
const payment = await signer.signPayment({
  amount: operationCost,
  recipient: 'storage-api.ordian.ai',
  operation: 'PUT /bucket/key',
  nonce: randomNonce()
});
```

### Access Control Enforcement

**Bucket-Level Isolation**:
- Each wallet automatically namespaced: `{walletAddress}-{bucketName}`
- Cross-wallet access impossible without presigned URLs
- Bucket ownership verified on every operation
- No shared permissions or group access

**Operation-Level Authorization**:
```typescript
// Before every operation
async function authorizeOperation(
  walletAddress: string, 
  bucketName: string, 
  operation: 'GET' | 'PUT' | 'DELETE' | 'LIST'
): Promise<boolean> {
  // Verify bucket ownership
  const bucket = await db.getBucket(walletAddress, bucketName);
  if (!bucket) return false;
  
  // Verify payment for operation
  const payment = await verifyX402Payment(request.headers);
  if (payment.walletAddress !== walletAddress) return false;
  
  return true;
}
```

### Presigned URL Security

**Temporary Public Access**:
- Agent pays x402 fee to generate presigned URL
- URL grants public access for limited time (max 7 days)
- No authentication required for URL holder
- Agent controls who can access via URL sharing

**URL Security Properties**:
```typescript
interface PresignedURL {
  url: string;                    // HMAC-signed URL with expiry
  expiresAt: Date;               // Maximum 7 days from generation
  method: 'GET' | 'PUT';         // Limited to single HTTP method
  walletAddress: string;         // Agent who paid for URL generation
  objectKey: string;             // Specific object only
}

// URL includes cryptographic signature
// https://storage-api.ordian.ai/bucket/key?signature=abc123&expires=1647814800
```

## Payment Security & x402 Integration

### Payment Verification Pipeline

**Real-Time Verification**:
```typescript
async function verifyX402Payment(
  paymentHeader: string, 
  expectedAmount: number,
  operation: string
): Promise<PaymentVerification> {
  // 1. Parse x402 payment signature
  const payment = X402.parsePayment(paymentHeader);
  
  // 2. Verify signature cryptographically  
  const isValidSignature = await X402.verifySignature(
    payment.signature,
    payment.walletAddress,
    payment.amount,
    payment.nonce
  );
  
  // 3. Check payment amount matches operation cost
  const operationCost = calculateOperationCost(operation);
  if (payment.amount !== operationCost) {
    throw new PaymentError('Amount mismatch');
  }
  
  // 4. Verify on Base mainnet (cached for performance)
  const onChainValid = await verifyOnChain(payment);
  
  // 5. Check for replay attacks
  const isReplay = await checkPaymentReplay(payment.nonce);
  
  return {
    valid: isValidSignature && onChainValid && !isReplay,
    walletAddress: payment.walletAddress,
    amount: payment.amount,
    txHash: payment.txHash
  };
}
```

### Anti-Fraud Mechanisms

**Replay Attack Prevention**:
- Nonce tracking for all payment signatures
- Time-bound payment validity (max 5 minutes)
- Per-wallet nonce sequence validation

**Economic Attack Mitigation**:
- Rate limiting per wallet address (100 req/sec)
- Maximum payment amounts per operation type
- Suspicious pattern detection and wallet flagging

**Payment Caching**:
- Cache verified payments for 60 seconds
- Reduce Base network calls for repeated operations
- Maintain strong consistency for billing accuracy

## Data Protection & Encryption

### Encryption at Rest

**Object-Level Encryption**:
```typescript
interface StorageEncryption {
  algorithm: 'AES-256-GCM';
  keyDerivation: 'PBKDF2-SHA256';
  keySource: 'HSM' | 'KMS';
  ivGeneration: 'crypto.randomBytes(16)';
}

// Each object encrypted with unique key
async function encryptObject(data: Buffer, objectKey: string): Promise<EncryptedObject> {
  const objectSalt = crypto.randomBytes(32);
  const encryptionKey = await deriveKey(objectKey, objectSalt);
  const iv = crypto.randomBytes(16);
  
  const cipher = crypto.createCipher('aes-256-gcm', encryptionKey, iv);
  const encrypted = Buffer.concat([cipher.update(data), cipher.final()]);
  const authTag = cipher.getAuthTag();
  
  return {
    data: encrypted,
    iv: iv,
    authTag: authTag,
    salt: objectSalt
  };
}
```

**Key Management**:
- Hardware Security Module (HSM) for master keys
- Per-object key derivation with unique salts
- Regular key rotation (quarterly)
- Secure key backup and recovery procedures

### Encryption in Transit

**TLS Configuration**:
- TLS 1.3 minimum version
- Perfect Forward Secrecy (PFS)
- Certificate pinning for client libraries
- HSTS headers for browser security

**API Request Signing**:
- All requests signed with wallet private key
- EIP-712 structured data signing
- Request body integrity verification
- Timestamp validation to prevent replays

## Content Security & Filtering

### Upload Content Restrictions

**Prohibited Content Types**:
```typescript
const BLOCKED_CONTENT_TYPES = [
  // Executables
  'application/x-executable',
  'application/x-msdownload', // .exe
  'application/x-sh',         // shell scripts
  'application/x-apple-diskimage', // .dmg
  
  // Potentially dangerous
  'application/x-shockwave-flash',
  'application/java-archive',
  
  // Illegal content indicators
  'application/x-bittorrent',
];

const MAX_OBJECT_SIZE = 5 * 1024 * 1024 * 1024; // 5TB
const MAX_BUCKET_SIZE = 50 * 1024 * 1024 * 1024; // 50TB per wallet
```

**Malware Scanning**:
- ClamAV integration for known malware signatures
- Suspicious file pattern detection
- Quarantine and notification system for threats
- Regular signature database updates

**Content Validation**:
```typescript
async function validateUpload(
  content: Buffer, 
  contentType: string, 
  filename: string
): Promise<ValidationResult> {
  // Check content type whitelist
  if (BLOCKED_CONTENT_TYPES.includes(contentType)) {
    throw new ContentError('Prohibited content type');
  }
  
  // Verify content matches declared type
  const detectedType = await detectMimeType(content);
  if (detectedType !== contentType) {
    throw new ContentError('Content type mismatch');
  }
  
  // Scan for malware
  const malwareScan = await scanForMalware(content);
  if (malwareScan.detected) {
    throw new SecurityError('Malware detected');
  }
  
  return { valid: true };
}
```

### OFAC Compliance & Wallet Screening

**Real-Time Sanctions Screening**:
```typescript
interface OFACScreening {
  provider: 'Chainalysis' | 'TRM Labs';
  screeningFrequency: 'real-time' | 'daily';
  riskThreshold: 'high' | 'medium' | 'low';
}

async function screenWallet(walletAddress: string): Promise<WalletRisk> {
  // Check OFAC sanctions list
  const sanctions = await chainalysis.screenAddress(walletAddress);
  
  if (sanctions.isSanctioned) {
    await blockWallet(walletAddress, 'OFAC sanctions');
    throw new ComplianceError('Sanctioned wallet detected');
  }
  
  // Risk scoring
  const riskScore = await chainalysis.getRiskScore(walletAddress);
  
  return {
    address: walletAddress,
    riskLevel: riskScore.level,
    sanctions: sanctions,
    screeningDate: new Date()
  };
}
```

**Ongoing Monitoring**:
- Daily re-screening of active wallets
- Transaction monitoring for suspicious patterns
- Large transfer alerts (>$10k USD equivalent)
- Automatic wallet blocking for high-risk addresses

## Infrastructure Security

### Network Security

**API Gateway Security**:
```typescript
// Rate limiting configuration
const rateLimits = {
  perWallet: {
    requests: 100,      // requests per second
    window: 1000,       // 1 second window
    burst: 150          // burst allowance
  },
  global: {
    requests: 10000,    // global requests per second
    ddosThreshold: 50000 // DDoS detection threshold
  }
};

// CORS configuration for browser clients
const corsConfig = {
  origin: ['https://ordian.ai', 'https://*.ordian.ai'],
  methods: ['GET', 'PUT', 'POST', 'DELETE', 'HEAD'],
  allowedHeaders: ['Content-Type', 'X-Payment', 'Authorization'],
  credentials: false  // No cookies/credentials needed
};
```

**DDoS Protection**:
- Cloudflare DDoS protection and WAF
- Rate limiting with exponential backoff
- Geoblocking for high-risk countries
- Automatic IP blocking for attack patterns

### MinIO Backend Security

**Access Control**:
```json
{
  "minio_iam_policy": {
    "Version": "2012-10-17",
    "Statement": [
      {
        "Effect": "Allow",
        "Principal": {"AWS": "ordian-api-server"},
        "Action": ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
        "Resource": "arn:aws:s3:::*/*"
      }
    ]
  }
}
```

**Data Integrity**:
- Erasure coding for data redundancy (EC:4)
- Automatic bitrot detection and healing
- Regular consistency checks and repairs
- Backup verification and restore testing

### Database Security

**SQLite Security Configuration**:
```typescript
const dbConfig = {
  // Encryption at rest
  pragma: [
    'PRAGMA cipher_compatibility = 4',
    'PRAGMA kdf_iter = 256000',
    'PRAGMA cipher_memory_security = ON'
  ],
  
  // Access control
  readonly: false,
  fileMustExist: true,
  
  // Performance vs security
  synchronous: 'FULL',  // Ensure durability
  journal_mode: 'WAL',  // Write-ahead logging
};

// Prepared statements to prevent injection
const queries = {
  getBucket: db.prepare('SELECT * FROM buckets WHERE wallet_address = ? AND bucket_name = ?'),
  logUsage: db.prepare('INSERT INTO usage_logs (wallet_address, operation_type, amount_usdc) VALUES (?, ?, ?)')
};
```

**Backup & Recovery**:
- Continuous WAL-based replication
- Point-in-time recovery (PITR)
- Encrypted backups to secure storage
- Regular restore testing procedures

## Incident Response & Monitoring

### Security Monitoring

**Real-Time Alerting**:
```typescript
const securityAlerts = [
  {
    name: 'HighVolumeWallet',
    condition: 'wallet requests > 1000/minute',
    action: 'temporary_rate_limit',
    notify: ['security@ordian.ai']
  },
  {
    name: 'SanctionedWalletAccess', 
    condition: 'blocked wallet API access',
    action: 'immediate_block',
    notify: ['compliance@ordian.ai', 'legal@ordian.ai']
  },
  {
    name: 'MalwareDetected',
    condition: 'malware scan positive',
    action: 'quarantine_object',
    notify: ['security@ordian.ai']
  }
];
```

**Audit Logging**:
- All API requests logged with wallet addresses
- Payment verification results
- Object access patterns and anomalies
- Administrative actions and privilege usage

### Incident Response Plan

**Security Incident Classification**:
- **P0 (Critical)**: Data breach, payment fraud, service compromise
- **P1 (High)**: Malware detection, OFAC violation, large-scale attack
- **P2 (Medium)**: Suspicious activity, failed authentication patterns
- **P3 (Low)**: Policy violations, minor security events

**Response Procedures**:
```typescript
interface IncidentResponse {
  detection: 'automated' | 'manual';
  containment: string[];      // Immediate actions
  investigation: string[];    // Analysis steps  
  recovery: string[];        // Restoration actions
  postIncident: string[];    // Lessons learned
}

const p0Response: IncidentResponse = {
  detection: 'automated',
  containment: [
    'Disable affected wallets immediately',
    'Block suspicious IP addresses', 
    'Isolate compromised infrastructure',
    'Notify law enforcement if required'
  ],
  investigation: [
    'Forensic analysis of logs and data',
    'Determine attack vector and scope',
    'Identify affected customers and data'
  ],
  recovery: [
    'Restore from clean backups',
    'Re-enable services after security validation',
    'Customer notification and remediation'
  ],
  postIncident: [
    'Update security controls',
    'Staff training and process improvement',
    'External security audit'
  ]
};
```

## Privacy & Data Governance

### Data Minimization

**Limited Data Collection**:
- Only collect data necessary for service operation
- No behavioral analytics or user profiling  
- Minimal metadata storage
- Anonymous usage statistics only

**Data Retention**:
```typescript
const dataRetentionPolicy = {
  objects: 'user_controlled',        // Agent determines retention
  metadata: '90_days',              // Service metadata
  auditLogs: '7_years',             // Compliance requirement
  paymentLogs: '7_years',           // Financial compliance
  errorLogs: '30_days'              // Debugging only
};
```

### GDPR Compliance

**Data Subject Rights**:
- **Right to Access**: API endpoint to retrieve all data for wallet
- **Right to Rectification**: Object update/replacement capabilities
- **Right to Erasure**: Object and account deletion
- **Right to Portability**: S3-compatible export format

```typescript
// GDPR compliance endpoints
app.get('/gdpr/data/:walletAddress', async (req, res) => {
  const data = await exportAllWalletData(req.params.walletAddress);
  res.json(data);
});

app.delete('/gdpr/wallet/:walletAddress', async (req, res) => {
  await deleteAllWalletData(req.params.walletAddress);
  res.status(204).send();
});
```

### Cross-Border Data Transfer

**Data Residency Options**:
- Default: US East (Virginia)
- EU customers: EU West (Ireland) 
- APAC customers: Asia Pacific (Singapore)
- Configurable via `X-Data-Region` header

## Security Best Practices for Agents

### Secure Agent Development

**Payment Security**:
```typescript
// ✅ Correct payment implementation
const client = new OrdianStorageClient({
  paymentSigner: secureWalletClient,
  baseUrl: 'https://storage-api.ordian.ai'
});

// ❌ Insecure - don't hardcode private keys
const badClient = new OrdianStorageClient({
  privateKey: '0x1234...' // Never do this!
});
```

**Access Patterns**:
```typescript
// ✅ Secure bucket naming
const bucketName = 'agent-memory-v2';  // Good: descriptive, no secrets

// ❌ Insecure bucket naming  
const badBucket = 'api-key-12345';     // Bad: contains sensitive data
```

### Agent Security Checklist

**Before Production**:
- [ ] Secure wallet key management (hardware wallet/HSM)
- [ ] Payment verification testing
- [ ] Rate limiting and error handling
- [ ] Data encryption for sensitive content
- [ ] Regular security dependency updates
- [ ] Audit logging for agent actions
- [ ] Incident response procedures

**Ongoing Security**:
- [ ] Monitor for unusual payment/storage patterns
- [ ] Regular wallet address security reviews
- [ ] Update to latest SDK versions
- [ ] Backup and recovery testing
- [ ] Security training for development team

## Compliance & Certifications

### Current Compliance

**Financial Compliance**:
- BSA/AML compliance program
- OFAC sanctions screening
- FinCEN MSB registration (future)
- State money transmitter licenses (future)

**Data Protection**:
- GDPR compliance (EU customers)
- CCPA compliance (California customers)  
- SOC 2 Type II (in progress)
- ISO 27001 (planned 2027)

### Security Auditing

**Regular Audits**:
- Quarterly penetration testing
- Annual third-party security assessment
- Continuous vulnerability scanning
- Bug bounty program (public launch Q3 2026)

**Audit Scope**:
- Payment verification and fraud prevention
- Access control and wallet isolation
- Infrastructure security and hardening
- Compliance with financial regulations

---

**Security is paramount for agent infrastructure. This security model provides defense-in-depth protection while maintaining the seamless agent experience that makes Ordian Storage unique.**

*Security that protects agents without slowing them down.*