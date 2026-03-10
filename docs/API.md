# Ordian Storage API Reference

> Complete REST API documentation for S3-compatible object storage with x402 micropayments

## Base URL

- **Production**: `https://storage-api.ordian.ai`
- **Testnet**: `https://storage-api-testnet.ordian.ai`
- **Local**: `http://localhost:3000`

## Authentication

Ordian Storage uses **wallet-based authentication** via x402 micropayments. Every request must include a valid x402 payment signature.

### Payment Header Format

```http
X-Payment: x402:<signature>:<amount>:<nonce>
```

### Example Request

```bash
curl -X PUT https://storage-api.ordian.ai/my-bucket/hello.txt \
  -H "X-Payment: x402:0x1234...abcd:0.000006:1234567890" \
  -H "Content-Type: text/plain" \
  -d "Hello, Ordian Storage!"
```

### Payment Calculation

Before making any request, calculate the exact payment amount:

```bash
# Get pricing for operation
curl https://storage-api.ordian.ai/pricing?operation=PUT&bytes=1024
# Response: {"cost_usdc": "0.000006"}
```

## Bucket Operations

### List Buckets

Get all buckets owned by the requesting wallet.

**Request:**
```http
GET /
```

**Response:**
```xml
<?xml version="1.0" encoding="UTF-8"?>
<ListAllMyBucketsResult xmlns="http://s3.amazonaws.com/doc/2006-03-01/">
    <Owner>
        <ID>0x1234567890abcdef1234567890abcdef12345678</ID>
        <DisplayName>0x1234567890abcdef1234567890abcdef12345678</DisplayName>
    </Owner>
    <Buckets>
        <Bucket>
            <Name>my-bucket</Name>
            <CreationDate>2026-03-10T19:00:00.000Z</CreationDate>
        </Bucket>
        <Bucket>
            <Name>agent-memory</Name>
            <CreationDate>2026-03-09T15:30:00.000Z</CreationDate>
        </Bucket>
    </Buckets>
</ListAllMyBucketsResult>
```

**Pricing:** $1.00 per million requests

### Create Bucket

Create a new bucket. Bucket names are automatically scoped to your wallet address.

**Request:**
```http
PUT /{bucket}
```

**Optional Headers:**
- `X-Storage-Class`: `hot` (default), `warm`, `cold`
- `X-Bucket-TTL`: Auto-cleanup after N seconds

**Response:**
```http
HTTP/1.1 200 OK
Location: /{bucket}

<?xml version="1.0" encoding="UTF-8"?>
<CreateBucketConfiguration>
    <LocationConstraint>us-east-1</LocationConstraint>
</CreateBucketConfiguration>
```

**Pricing:** $6.00 per million requests

### Delete Bucket

Delete an empty bucket. All objects must be deleted first.

**Request:**
```http
DELETE /{bucket}
```

**Response:**
```http
HTTP/1.1 204 No Content
```

**Error Response (Bucket Not Empty):**
```xml
<?xml version="1.0" encoding="UTF-8"?>
<Error>
    <Code>BucketNotEmpty</Code>
    <Message>The bucket you tried to delete is not empty</Message>
    <BucketName>my-bucket</BucketName>
    <RequestId>12345-67890</RequestId>
</Error>
```

**Pricing:** Free

### Head Bucket

Check if bucket exists and get metadata.

**Request:**
```http
HEAD /{bucket}
```

**Response:**
```http
HTTP/1.1 200 OK
X-Bucket-Region: us-east-1
X-Bucket-Storage-Class: hot
X-Bucket-Object-Count: 42
X-Bucket-Size-Bytes: 1048576
```

**Pricing:** $0.50 per million requests

## Object Operations

### Put Object

Store an object in a bucket.

**Request:**
```http
PUT /{bucket}/{key}
Content-Type: application/json
Content-Length: 1024
X-Storage-Class: hot

{"data": "Hello, World!"}
```

**Optional Headers:**
- `X-Storage-Class`: `hot`, `warm`, `cold`
- `X-Object-TTL`: Auto-delete after N seconds
- `X-Amz-Meta-*`: Custom metadata (max 2KB total)

**Response:**
```http
HTTP/1.1 200 OK
ETag: "d41d8cd98f00b204e9800998ecf8427e"

<?xml version="1.0" encoding="UTF-8"?>
<PutObjectResult>
    <Location>/{bucket}/{key}</Location>
    <Bucket>{bucket}</Bucket>
    <Key>{key}</Key>
    <ETag>"d41d8cd98f00b204e9800998ecf8427e"</ETag>
</PutObjectResult>
```

**Pricing:** $6.00 per million requests + storage costs

### Get Object

Retrieve an object from a bucket.

**Request:**
```http
GET /{bucket}/{key}
```

**Optional Headers:**
- `Range`: Get partial content (e.g., `bytes=200-1023`)
- `If-Modified-Since`: Conditional GET
- `If-None-Match`: ETag-based conditional GET

**Response:**
```http
HTTP/1.1 200 OK
Content-Type: application/json
Content-Length: 1024
ETag: "d41d8cd98f00b204e9800998ecf8427e"
Last-Modified: Mon, 10 Mar 2026 19:00:00 GMT
X-Amz-Meta-Agent: document-processor-v1.2

{"data": "Hello, World!"}
```

**Pricing:** $0.50 per million requests + data retrieval costs (warm/cold storage)

### Head Object

Get object metadata without downloading content.

**Request:**
```http
HEAD /{bucket}/{key}
```

**Response:**
```http
HTTP/1.1 200 OK
Content-Type: application/json
Content-Length: 1024
ETag: "d41d8cd98f00b204e9800998ecf8427e"
Last-Modified: Mon, 10 Mar 2026 19:00:00 GMT
X-Storage-Class: hot
X-Amz-Meta-Agent: document-processor-v1.2
```

**Pricing:** $0.50 per million requests

### Delete Object

Remove an object from a bucket.

**Request:**
```http
DELETE /{bucket}/{key}
```

**Response:**
```http
HTTP/1.1 204 No Content
X-Amz-Delete-Marker: true
```

**Pricing:** Free

### List Objects

List objects in a bucket with pagination and filtering.

**Request:**
```http
GET /{bucket}?list-type=2&prefix=logs/&max-keys=1000&continuation-token=abc123
```

**Query Parameters:**
- `list-type`: Always `2` (v2 API)
- `prefix`: Filter objects by key prefix
- `delimiter`: Group objects by delimiter (e.g., `/`)
- `max-keys`: Maximum objects to return (default: 1000, max: 1000)
- `continuation-token`: Pagination token for next page
- `start-after`: List objects after this key

**Response:**
```xml
<?xml version="1.0" encoding="UTF-8"?>
<ListBucketResult xmlns="http://s3.amazonaws.com/doc/2006-03-01/">
    <Name>my-bucket</Name>
    <Prefix>logs/</Prefix>
    <KeyCount>2</KeyCount>
    <MaxKeys>1000</MaxKeys>
    <IsTruncated>false</IsTruncated>
    <Contents>
        <Key>logs/2026-03-10.log</Key>
        <LastModified>2026-03-10T19:00:00.000Z</LastModified>
        <ETag>"abc123def456"</ETag>
        <Size>2048</Size>
        <StorageClass>hot</StorageClass>
    </Contents>
    <Contents>
        <Key>logs/2026-03-09.log</Key>
        <LastModified>2026-03-09T18:30:00.000Z</LastModified>
        <ETag>"def456ghi789"</ETag>
        <Size>1536</Size>
        <StorageClass>warm</StorageClass>
    </Contents>
</ListBucketResult>
```

**Pricing:** $1.00 per million requests

## Multipart Upload

For large files (>100MB), use multipart uploads for better reliability and performance.

### Initiate Multipart Upload

**Request:**
```http
POST /{bucket}/{key}?uploads
Content-Type: application/json
```

**Response:**
```xml
<?xml version="1.0" encoding="UTF-8"?>
<InitiateMultipartUploadResult xmlns="http://s3.amazonaws.com/doc/2006-03-01/">
    <Bucket>my-bucket</Bucket>
    <Key>large-file.zip</Key>
    <UploadId>VXBsb2FkSUQ</UploadId>
</InitiateMultipartUploadResult>
```

### Upload Part

**Request:**
```http
PUT /{bucket}/{key}?partNumber=1&uploadId=VXBsb2FkSUQ
Content-Length: 5242880

[binary data - 5MB chunk]
```

**Response:**
```http
HTTP/1.1 200 OK
ETag: "7d865e959b2466918c9863afca942d0f"
```

### Complete Multipart Upload

**Request:**
```http
POST /{bucket}/{key}?uploadId=VXBsb2FkSUQ
Content-Type: application/xml

<CompleteMultipartUpload xmlns="http://s3.amazonaws.com/doc/2006-03-01/">
   <Part>
      <ETag>"7d865e959b2466918c9863afca942d0f"</ETag>
      <PartNumber>1</PartNumber>
   </Part>
   <Part>
      <ETag>"9bb58f26192e4ba00f01e2e7b136bbd8"</ETag>
      <PartNumber>2</PartNumber>
   </Part>
</CompleteMultipartUpload>
```

**Response:**
```xml
<?xml version="1.0" encoding="UTF-8"?>
<CompleteMultipartUploadResult xmlns="http://s3.amazonaws.com/doc/2006-03-01/">
    <Location>/{bucket}/{key}</Location>
    <Bucket>my-bucket</Bucket>
    <Key>large-file.zip</Key>
    <ETag>"3858f62230ac3c915f300c664312c11f-2"</ETag>
</CompleteMultipartUploadResult>
```

### Abort Multipart Upload

**Request:**
```http
DELETE /{bucket}/{key}?uploadId=VXBsb2FkSUQ
```

**Response:**
```http
HTTP/1.1 204 No Content
```

**Pricing:** $6.00 per million requests (per part and completion)

## Presigned URLs

Generate temporary URLs for public access without authentication.

### Generate Presigned URL

**Request:**
```http
POST /{bucket}/{key}?presign&expires=3600&method=GET
```

**Query Parameters:**
- `expires`: URL expiry in seconds (max: 604800 = 7 days)
- `method`: HTTP method (`GET`, `PUT`, `POST`, `DELETE`)

**Response:**
```json
{
  "url": "https://storage-api.ordian.ai/my-bucket/hello.txt?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=...",
  "expires": "2026-03-10T20:00:00.000Z",
  "method": "GET"
}
```

**Usage Example:**
```bash
# URL is publicly accessible for specified duration
curl "https://storage-api.ordian.ai/my-bucket/hello.txt?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=..."
```

**Pricing:** $1.00 per million URLs generated

## Storage Classes

### Hot Storage (Default)
- **Use case**: Frequently accessed data, agent memory, active workflows
- **Access time**: Instant (<1ms)
- **Storage cost**: $0.018/GB/month
- **Retrieval cost**: None

### Warm Storage  
- **Use case**: Periodically accessed data, archived conversations
- **Access time**: Fast (1-5 seconds)
- **Storage cost**: $0.009/GB/month  
- **Retrieval cost**: $0.01/GB

### Cold Storage
- **Use case**: Long-term archives, compliance data, backups
- **Access time**: Moderate (1-5 minutes)
- **Storage cost**: $0.004/GB/month
- **Retrieval cost**: $0.03/GB

### Storage Class Transitions

**Automatic Transitions** (via lifecycle rules):
```http
PUT /{bucket}?lifecycle
Content-Type: application/xml

<LifecycleConfiguration>
    <Rule>
        <ID>transition-to-warm</ID>
        <Status>Enabled</Status>
        <Filter>
            <Prefix>archives/</Prefix>
        </Filter>
        <Transition>
            <Days>30</Days>
            <StorageClass>warm</StorageClass>
        </Transition>
    </Rule>
</LifecycleConfiguration>
```

**Manual Transitions**:
```http
PUT /{bucket}/{key}?storage-class=warm
```

## Error Responses

All errors follow S3 XML error format:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<Error>
    <Code>NoSuchBucket</Code>
    <Message>The specified bucket does not exist</Message>
    <BucketName>non-existent-bucket</BucketName>
    <RequestId>12345-67890-abcdef</RequestId>
    <HostId>ordian-storage-api-v1</HostId>
</Error>
```

### Common Error Codes

| Code | HTTP Status | Description |
|------|-------------|-------------|
| `PaymentRequired` | 402 | Invalid or missing x402 payment |
| `AccessDenied` | 403 | Wallet doesn't own this bucket |
| `NoSuchBucket` | 404 | Bucket doesn't exist |
| `NoSuchKey` | 404 | Object doesn't exist |
| `BucketAlreadyExists` | 409 | Bucket name already taken |
| `BucketNotEmpty` | 409 | Can't delete non-empty bucket |
| `InternalError` | 500 | Server-side error |

## Rate Limits

Per wallet address:
- **100 requests/second** (burst)
- **1000 requests/minute** (sustained)
- **10GB/hour** upload bandwidth
- **100GB/hour** download bandwidth

Rate limit headers included in responses:
```http
X-RateLimit-Limit: 100
X-RateLimit-Remaining: 95
X-RateLimit-Reset: 1647814800
```

## Pricing Summary

| Operation | Price | Unit |
|-----------|-------|------|
| **PUT/POST/COPY** | $6.00 | per million requests |
| **GET/HEAD** | $0.50 | per million requests |
| **LIST** | $1.00 | per million requests |
| **DELETE** | Free | - |
| **Hot Storage** | $0.018 | per GB/month |
| **Warm Storage** | $0.009 | per GB/month |
| **Cold Storage** | $0.004 | per GB/month |
| **Warm Retrieval** | $0.01 | per GB |
| **Cold Retrieval** | $0.03 | per GB |
| **Presigned URLs** | $1.00 | per million URLs |
| **Data Transfer** | Free | all egress/ingress |

### Pricing Examples

**Small Agent Memory (1GB, 1k reads/month)**:
- Storage: 1GB × $0.018 = $0.018
- Reads: 1,000 × $0.50/1M = $0.0005  
- **Total: $0.0185/month**

**Document Processing (10GB temp files, 500 operations)**:
- Storage: 10GB × $0.018 = $0.18
- Operations: 500 × $6.00/1M = $0.003
- **Total: $0.183/month**

## SDK Examples

### TypeScript/Node.js

```typescript
import { OrdianStorageClient } from '@ordian/storage-sdk';

const client = new OrdianStorageClient({
  baseUrl: 'https://storage-api.ordian.ai',
  paymentSigner: walletClient // viem WalletClient
});

// Store data
await client.putObject('my-bucket', 'data.json', {
  body: JSON.stringify({ hello: 'world' }),
  contentType: 'application/json'
});

// Retrieve data  
const response = await client.getObject('my-bucket', 'data.json');
const data = await response.json();
```

### Python

```python
import boto3
from ordian_storage import OrdianS3Client

# Use with boto3 (S3-compatible)
client = OrdianS3Client(
    endpoint_url='https://storage-api.ordian.ai',
    payment_signer=wallet_signer
)

# Standard S3 operations work
client.put_object(
    Bucket='my-bucket',
    Key='data.json',
    Body=json.dumps({'hello': 'world'})
)

response = client.get_object(Bucket='my-bucket', Key='data.json')
data = json.loads(response['Body'].read())
```

### CLI

```bash
# Install Ordian Storage CLI
npm install -g @ordian/storage-cli

# Configure wallet
ordian-storage config set --signer-private-key 0x1234...

# Use like AWS CLI
ordian-storage cp local-file.txt ordian://my-bucket/remote-file.txt
ordian-storage ls ordian://my-bucket/
ordian-storage sync ./local-folder ordian://my-bucket/folder/
```

## Status & Health

### Health Check

**Request:**
```http
GET /health
```

**Response:**
```json
{
  "status": "healthy",
  "version": "1.0.0",
  "services": {
    "minio": "healthy",
    "database": "healthy", 
    "payment_verifier": "healthy"
  },
  "timestamp": "2026-03-10T19:00:00.000Z"
}
```

### API Status

**Request:**
```http
GET /status  
```

**Response:**
```json
{
  "api_version": "v1",
  "payment_network": "base-mainnet",
  "supported_currencies": ["USDC"],
  "rate_limits": {
    "requests_per_second": 100,
    "requests_per_minute": 1000
  },
  "storage_classes": ["hot", "warm", "cold"],
  "max_object_size": "5TB",
  "max_multipart_size": "50TB"
}
```

---

This API provides S3-compatible object storage with the convenience of x402 micropayments, enabling truly autonomous AI agent storage workflows.