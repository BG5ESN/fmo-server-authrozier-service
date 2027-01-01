# FMO Server Authorizer Service

> [中文](README.md)

**v1.2.2** | .NET 10.0 | Ed25519 | CBOR | Self-contained Single Binary

---

FMO (FM Over Internet) Server Authorizer Service is a standalone device authenticator for the amateur radio FMO digital communication network.

It performs device identity verification offline through a three-layer certificate chain: **Root CA → Intermediate CA → User/Device Certificate**. The deploying party holds the root certificate and runs its own instance without depending on a real-time central authentication service.

```
Device ──MQTT CONNECT──▶ EMQX Broker ──POST /auth──▶ SAS
  (username+password)         HTTP Callback          Cert Chain Verify + ACL
```

---

## Background and Design Goals

Digital communication networks that rely on a central authentication server generally have the following limitations:

| Problem | Description |
|---------|-------------|
| **Single Point of Failure** | When the central service is unavailable, users may be unable to log in |
| **Ongoing Maintenance** | Requires dedicated staff to keep authentication infrastructure running |
| **External Dependencies** | Building an independent trusted network has a relatively high cost for individuals or small groups |

This service moves the trust anchor from a central server to the root certificate held by the deploying party, providing an implementation path for self-hosted authentication.

## Trust Model

This service uses the PKI (Public Key Infrastructure) trust model:

```
Root Certificate (Root CA)
 └─ Intermediate Certificate (Intermediate CA)
     └─ User/Device Certificate
```

- **Root Certificate** – Trust anchor, stored offline by the deploying party; it typically does not issue user certificates directly.
- **Intermediate Certificate** – Issued by the Root CA for routine user and device management; it can be rotated periodically or issued per subnet.
- **User/Device Certificate** – Issued by the Intermediate CA, bound to a specific radio device or operator callsign, and used as identity proof for connections.

Verification runs locally: the authenticator loads root certificates at startup and determines an FMO device's identity by checking the certificate chain's signatures, validity periods, and revocation status, without querying an online database.

## Self-Hosted Certificate Authentication

The authentication policy is as follows:

- Authentication results do not depend on the request's network location (intranet or public internet).
- Existing session state is not reused, and no long-lived authentication token is issued.
- Every connection request must carry a valid device certificate, which this service verifies independently.

Only devices that pass verification can establish a connection; when the network environment is not fully controlled, this reduces the risk of unauthorized access.

## Key Features

- Offline Verification – Certificate chain validation runs locally; typically no internet connection is required
- Self-Hosted Authentication – Verification is performed on every connection
- Lightweight Deployment – Single binary with few configuration items; suitable for embedded or lightweight servers
- Three-Layer PKI Chain – Root CA → Intermediate CA → User Cert
- Ed25519 Signatures – Elliptic-curve signature algorithm
- CBOR Encoding – More compact than JSON; suitable for bandwidth-constrained scenarios
- CRL Revocation Checking – Certificate revocation status lookup with periodic refresh
- Login Audit Archive – Login payloads and certificate chains archived per callsign; logs include Root SN and request ID
- EMQX HTTP Auth Integration – Acts as an EMQX Broker HTTP authentication callback
- Cluster Support – Multiple MQTT Brokers share a single SAS instance for authentication
- OTA Update – Built-in version checking; upgrades are applied by the official installer script
- Cross-Platform – Windows / Linux / macOS (x64 & ARM64)
- Docker Compose Deployment – Orchestrates SAS and EMQX with a preconfigured internal HTTP authentication callback
- Persistent Runtime Configuration – `sas-data` and `emqx-data` volumes retain configuration, certificates, and broker data
- Image-Based Updates – Pull the GHCR image and let Compose recreate services

## Typical Deployment Scenarios

### Personal FMO Gateway

The deploying party generates a root certificate and issues certificates for its own FMO devices; only devices holding an issued certificate can connect.

### Club Shared Reflector

The club administrator holds the root certificate and issues intermediate and user certificates to members; members connect to club resources with their certificates.

### Emergency Communication Field Network

For a temporary emergency network, a certificate hierarchy can be generated on site; participating stations form a network with pre-provisioned certificates and do not depend on external networks.

## Tech Stack

| Component | Technology |
|-----------|-----------|
| Runtime | .NET 10.0 (self-contained; no .NET runtime installation required) |
| Signature Algorithm | Ed25519 ([Chaos.NaCl](https://www.nuget.org/packages/Chaos.NaCl.Standard)) |
| Serialization | CBOR ([System.Formats.Cbor](https://www.nuget.org/packages/System.Formats.Cbor)) |
| HTTP Server | HttpListener (built-in) |
| Distribution | Single-file self-contained binary (PublishSingleFile) |

---

## System Requirements

SAS is published as a .NET 10 self-contained single-file binary. **Self-contained only means that no .NET runtime installation is required; it does not mean the binary runs on any legacy OS.** The .NET 10 official support matrix applies:

| Platform | Minimum | Architecture | Notes |
|----------|---------|--------------|-------|
| Windows | Windows 10 1607 / Windows Server 2012 | x64 | Windows Server 2012 / 2012 R2 require ESU; Windows Server 2016 or later is recommended |
| Linux | glibc 2.27+; recommended: Ubuntu 22.04+ / Debian 13+ / RHEL 8+; or musl 1.2.3+; recommended: Alpine 3.21+ | x64 / ARM64 | The Docker image provided in this repository is recommended |
| macOS | macOS 15+ | Apple Silicon / Intel | Limited by the .NET 10 support matrix |

> **Do not deploy SAS on Windows 7 or Windows Server 2008 R2.** These operating systems are not supported by .NET 10. On Windows Server 2008 R2, .NET 10 GC Regions are known to add a fixed ~4 GiB to the kernel paged pool (Pool Paged Bytes). That memory is not allocated by SAS application code and cannot be removed by upgrading SAS. Upgrade the operating system, or deploy on Linux / Docker instead.

---

## Installation

### From the Device Management Dashboard (Recommended)

The FMO device management dashboard provides installation scripts and preconfigured parameters for each platform.

### Download Pre-built Binaries

Download the package for the target platform from Releases:

| Platform | File | Notes |
|----------|------|-------|
| Windows x64 | `sas-win-x64.zip` | Extract and run `sas.exe` |
| Linux x64 | `sas-linux-x64.tar.gz` | `tar xzf` then run `./sas` |
| Linux ARM64 | `sas-linux-arm64.tar.gz` | For Raspberry Pi and similar devices; same usage |
| macOS Apple Silicon | `sas-osx-arm64.tar.gz` | M1/M2/M3/M4; run `./sas` in a terminal |
| macOS Intel | `sas-osx-x64.tar.gz` | Intel-based Mac; same usage |

No .NET runtime installation is required; extract and run.

### Build from Source

```bash
# Build all platforms (outputs to bin/)
./scripts/publish.ps1

# Build single platform (self-contained, no .NET runtime needed)
dotnet publish src/Sas.csproj -c Release -r <RID> --self-contained -p:PublishSingleFile=true -o out
```

Supported RIDs (Runtime Identifiers):

| RID | Platform |
|-----|----------|
| `win-x64` | Windows x64 |
| `linux-x64` | Linux x64 |
| `linux-arm64` | Linux ARM64 |
| `osx-arm64` | macOS Apple Silicon |
| `osx-x64` | macOS Intel |

---

## Quick Start

### Windows Desktop

```
Run sas.exe, complete interactive setup, then start
```

Configuration is persisted; subsequent launches start directly.

### Linux Command Line

```bash
# First run (writes config)
./sas --server-uid 12345 --server-callsign BG5ESN \
      --mqtt-host your-mqtt-broker.com --cert-fingerprint gjJGc7...base64url...xY

# Subsequent runs (config persisted at ~/.sas/config.json)
./sas
```

### Service Availability Check

```bash
curl -X POST http://127.0.0.1:8080/auth \
  -H "Content-Type: application/json" \
  -d '{"username":"BG6VMZ","password":"...base64url..."}'
# → {"result":"deny"} (expected without a valid certificate; indicates the service is responding)
```

---

## Docker Compose Deployment

The included `docker-compose.yml` starts SAS and EMQX together. EMQX and SAS share an internal Docker network, and the HTTP authenticator is preconfigured to call `http://sas:8080/auth`; no additional Dashboard authentication setup is required.

```bash
# Create the deployment configuration and set the server UID, callsign,
# the device-facing broker address (SAS_MQTT_HOST), certificate fingerprint,
# and EMQX Dashboard password.
cp .env.example .env

# Start SAS and EMQX.
docker compose up -d

# View service logs.
docker compose logs -f sas emqx
```

In Windows PowerShell:

```powershell
Copy-Item .env.example .env
```

Published ports:

| Service | Address | Purpose |
|---------|---------|---------|
| EMQX MQTT | `tcp://<server>:1883` | FMO device connections |
| EMQX Dashboard | `http://<server>:18083` | Sign in with the Dashboard credentials in `.env` |

`SAS_MQTT_HOST` is the **device-facing** broker address (the `url` in the APRS STATION broadcast): SAS matches it against `targetUrl` in the device payload and it is part of the signed proof. Setting it to the Compose service name `emqx` (or `localhost`) makes every device login fail with `server identity mismatch`. Leaving it empty makes `docker compose up` stop with that explanation.

The SAS HTTP authentication port is exposed only on the internal Compose network and is not reachable directly from the host. The `sas-data` volume persists SAS configuration and root certificates, while `emqx-data` persists EMQX data. Removing these volumes deletes configuration and data; do so only for a full reinitialization.

Update flow: pull the latest images, then let Compose recreate only the services that require an update.

```bash
docker compose pull
docker compose up -d
```

This two-command workflow pulls images and recreates services without manually stopping, deleting, or creating containers. A single-instance service still has a brief connection interruption during recreation.

---

## EMQX Configuration

Configure HTTP Password Authentication in EMQX Dashboard:

```
Auth Type: Password-Based
Auth Mechanism: HTTP
Method: POST
URL: http://<sas-host>:8080/auth
Headers: { "content-type": "application/json" }
Body: { "username": "${username}", "password": "${password}" }
```

On successful authentication, `client_attrs` includes `fmo_root_fingerprint` (the matched, verified trust root), `fmo_issuer_fingerprint` (the verified intermediate CA that issued the user certificate), and `fmo_user_fingerprint` (the verified user's certificate, not the destination server's), in addition to `callsign` and `uid`. All three are SHA-256 fingerprints of the certificate's to-be-signed CBOR, encoded as unpadded Base64URL. Audit rules can select these attributes to attribute events to the verified certificates. Denials do not include them.

Successful responses also include `fmo_ca_contact_email` when the verified chain offers a valid single mailbox: the root's `issuer.email` takes precedence over the intermediate's `subject.email`. The attribute is omitted if neither is usable. The audit service decides whether to send any notification.

---

## Configuration Reference

On first run, SAS writes configuration to the default configuration file. The default path is resolved in this order:

1. `--config <path>` on the command line
2. `SAS_CONFIG` environment variable
3. System config for the standard install directory (only when the file exists):
   - Linux: executable in `/opt/fmo-sas` → `/etc/fmo-sas/config.json`
   - macOS: executable in `/usr/local/opt/fmo-sas` → `/usr/local/etc/fmo-sas/config.json`
4. `~/.sas/config.json` (Windows: `%USERPROFILE%\.sas\config.json`)

The official installer always passes `--config` explicitly. This file is the single source of configuration; no arguments are needed on subsequent launches.

### config.json Structure

```json
{
  "server": {
    "uid": 0,
    "callsign": "",
    "issuerSn": 0,
    "certFingerprint": "",
    "admins": [{ "uid": 0, "certFingerprint": "", "role": "admin" }]
  },
  "mqtt": {
    "host": "",
    "port": 1883,
    "clusters": [{"uid": 0, "callsign": "", "mqtt_host": "", "mqtt_port": 1883, "certFingerprint": ""}]
  },
  "trust": { "allowIssuerSn": [], "rootsDir": "~/.sas/roots" },
  "crl": { "refreshSec": 14400, "mode": "soft" },
  "http": {
    "addr": "0.0.0.0",
    "port": 8080,
    "ttlSec": 14400,
    "responseTemplate": "emqx",
    "maxBodyBytes": 65536,
    "maxPasswordBytes": 32768,
    "maxConcurrent": 128,
    "rateLimit": {
      "enabled": true,
      "globalPerMinute": 600,
      "breakerEnabled": true,
      "breakerFailures": 20,
      "breakerWindowSec": 300,
      "breakerBanSec": 600
    }
  },
  "update": { "enabled": true },
  "log": { "level": "Info" },
  "archive": {
    "enabled": true,
    "dir": "/data/sas/archive",
    "recordDenied": true,
    "recordDeniedPayload": false,
    "deniedPayloadSampleRate": 0.0,
    "retentionDays": 30,
    "maxFileBytes": 16777216,
    "maxRecordBytes": 16384
  }
}
```

### Required Fields

| Field | Description | Source |
|-------|-------------|--------|
| `server.uid` | Server unique ID | FMO management dashboard |
| `server.callsign` | Server callsign | Same, e.g. `BG5ESN` |
| `mqtt.host` | Address devices use to reach the broker | Broker IP or domain; must match the `url` in the APRS STATION broadcast (never `emqx` in Docker Compose) |
| `server.certFingerprint` | Server cert SHA-256 fingerprint (base64url) | FMO dashboard "Certificate Fingerprint" |

### CLI Arguments

| Argument | Config Field | Default |
|----------|-------------|:-------:|
| `--server-uid` | `server.uid` | Required |
| `--server-callsign` | `server.callsign` | Required |
| `--mqtt-host` | `mqtt.host` | Required |
| `--cert-fingerprint` | `server.certFingerprint` | Required |
| `--mqtt-port` | `mqtt.port` | 1883 |
| `--http-port` | `http.port` | 8080 |
| `--http-addr` | `http.addr` | 0.0.0.0 |
| `--http-ttl` | `http.ttlSec` | 14400 |
| `--allow-issuer-sn` | `trust.allowIssuerSn` | All |
| `--roots-dir` | `trust.rootsDir` | `~/.sas/roots` |
| `--issuer-sn` | `server.issuerSn` | 0 |
| `--crl-refresh` | `crl.refreshSec` | 14400 |
| `--crl-mode` | `crl.mode` | soft |
| `--log-level` | `log.level` | Info |
| `--archive-dir` | `archive.dir` | `~/.sas/archive` |
| `--archive-retention` | `archive.retentionDays` | 30 |

> **Config Hot-Update**: When `~/.sas/config.json` already exists, launching with CLI arguments will automatically update the corresponding fields and save — no manual editing required.

### Login Audit & Archive

Every HTTP authentication produces a structured log line. Successful logins store the complete signed payload; failed logins store a summary by default to keep high-frequency failures from consuming disk space.

The log includes the Root CA and Intermediate CA that issued the user certificate, plus a request ID linking the line to its archive record:

```text
[INFO ] HTTP auth: allow callsign=BG6VMZ rootSn=1 rootFp=1a2b3c4d rootName=BG5ESN issuerSn=1001 issuerFp=7f8e9d0c issuerName=bd4wpw payloadLen=3120 payloadSha256=3f2a9c1d4b5e6f70 passwordLen=4160 req=a1b2c3d4e5f6
[WARN ] HTTP auth: deny callsign=BG6VMZ rootSn=1 rootFp=1a2b3c4d rootName=BG5ESN issuerSn=1001 issuerFp=7f8e9d0c issuerName=bd4wpw payloadLen=3120 payloadSha256=3f2a9c1d4b5e6f70 passwordLen=4160 req=0f9e8d7c6b5a reason="timestamp expired"
```

`rootFp` / `issuerFp` are the first 8 hex characters of the certificate fingerprint, used to distinguish CAs that share the same SN.

Entry-point protections:

- `username` is limited to 32 UTF-8 bytes and only `A-Z 0-9 / -`; invalid requests are denied before any parsing or archiving.
- Global rate limit defaults to 600 requests/minute.
- A callsign with 20 failures within 5 minutes is temporarily blocked for 10 minutes. Only failures after the proof has been verified and the requested username matches the certificate callsign count, so replayed certificate packages cannot affect legitimate users.
- `http.maxPasswordBytes` rejects oversized password fields.
- Untrusted values are escaped before being written to the plain-text log.

Records are grouped by callsign and day, one JSON object per line:

```text
~/.sas/archive/
  BG6VMZ/
    2026-11-18.jsonl
  BD4WPW/
    2026-11-18.jsonl
```

Directory names use the uppercase callsign with `/` replaced by `_` (for example `BG6VMZ/P` → `BG6VMZ_P`). The valid callsign alphabet excludes `_`, so this mapping cannot collide; the record's `callsign` field always keeps the original value.

```json
{
  "v": 1,
  "ts": "2026-11-18T20:34:56.789+08:00",
  "requestId": "a1b2c3d4e5f6",
  "callsign": "BG6VMZ",
  "result": "allow",
  "reason": null,
  "rootSn": 1,
  "rootFp": "1a2b3c4d5e6f7890a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6e7f8091a2b3c4d5e",
  "rootName": "BG5ESN",
  "issuerSn": 1001,
  "issuerFp": "7f8e9d0c1b2a34560f1e2d3c4b5a69788697a8b9c0d1e2f30415263748596071",
  "issuerName": "bd4wpw",
  "userUid": 50001,
  "role": "user",
  "claimedRole": "user",
  "targetCallsign": "BG5ESN",
  "targetUid": 5001,
  "targetUrl": "fmo.example.com",
  "targetPort": 1883,
  "timestamp": 1783291399,
  "passwordLength": 4160,
  "passwordSha256": "9c1d4b5e6f70a1b2",
  "payloadLength": 3120,
  "payloadSha256": "3f2a9c1d4b5e6f70",
  "password": "eyJjZXJ0UGFja2FnZSI6...",
  "payload": { "certPackage": { "...": "complete original payload" } }
}
```

- Successful logins store the full `password` and `payload`.
- Failed logins store a summary by default: `password` and `payload` are `null`, while lengths, `passwordSha256`, `payloadSha256`, failure reason, and certificate chain details are kept. Set `archive.recordDeniedPayload=true` or use `archive.deniedPayloadSampleRate` to keep full failed payloads.
- Malformed requests that cannot be decoded are only logged, not archived.
- SAS does not record the source IP. To locate a device's real IP, use the EMQX client list or connection logs.
- On Linux the archive directory is created as `0700` and files as `0600`. Payloads contain no private keys, but do contain the full certificate chain and signatures; they should not be shared publicly.
- `archive.retentionDays` controls retention; `archive.maxFileBytes` is the target file-size cap (overflow goes to `.1`, `.2`, ...; a single record is never split, so a file may exceed the cap by one record); `archive.maxRecordBytes` caps each record and degrades it to a summary, a trimmed summary, or a core-fields record while always emitting valid JSON.
- In Docker the archive lives in the `sas-data` volume. Set `TZ` to split files by local date (Compose defaults to `Asia/Shanghai`).

Inspect recent records:

```bash
tail -n 20 ~/.sas/archive/BG6VMZ/2026-11-18.jsonl | jq .
```

### Admin Management

SAS provides interactive admin management commands to configure additional admin privileges:

```bash
# Add admin (interactive)
sas --add-admin [--config <path>]

# Remove admin (interactive)
sas --remove-admin [--config <path>]

# List current admins
sas --list-admins [--config <path>]
```

- The **super role** requires both the server's own UID and certificate fingerprint (`user.uid == server.uid` and the cert fingerprint equals `server.certFingerprint`) — no additional configuration is required
- The admin list only stores regular admins (admin role), stored in the `Server.admins` array in `config.json`; entries match on UID + certificate fingerprint
- Use `--config <path>` to specify a non-default config file location

For Docker Compose deployments, manage administrators interactively in the running SAS container:

```bash
docker exec -it fmo-sas dotnet sas.dll --add-admin
docker exec -it fmo-sas dotnet sas.dll --remove-admin
docker exec -it fmo-sas dotnet sas.dll --list-admins
```

### Cluster Management

When multiple MQTT Brokers share a single SAS instance, cluster nodes can be added:

```bash
# Add cluster node (interactive)
sas --add-cluster [--config <path>]

# Remove cluster node (interactive)
sas --remove-cluster [--config <path>]

# List current cluster nodes
sas --list-clusters [--config <path>]
```

- Cluster node information is stored in the `Mqtt.clusters` array in `config.json`
- Once added, devices connecting to these Brokers can also authenticate through this SAS
- The cluster node's UID plus matching certificate fingerprint grants the super role on that node

For Docker Compose deployments, register an independent FMO service through the shared SAS configuration volume:

```bash
# Enter the external FMO service UID, callsign, MQTT host, port, and certificate fingerprint when prompted
docker exec -it fmo-sas dotnet sas.dll --add-cluster

# List or remove registered external services
docker exec -it fmo-sas dotnet sas.dll --list-clusters
docker exec -it fmo-sas dotnet sas.dll --remove-cluster

# Reload the updated configuration in the long-running SAS process
docker compose restart sas
```

The external service's MQTT Host should be a hostname or IP address reachable by devices, rather than a service name on this Compose network.

### Startup Address Display

When `http.addr` is set to `0.0.0.0`, SAS lists the available IPv4 addresses with their corresponding auth endpoint URLs at startup.

---

## OTA Update

SAS has built-in version checking. Upgrades are performed by the official installer script, which replaces the program files while keeping the configuration and data directories intact:

```bash
# Check for updates and print the upgrade command
sas --update

# Download and run the official upgrade script (Linux / macOS)
sas --update --yes
```

Or run it manually:

```bash
curl -fsSL https://bg5esn.com/share/fmo/sas-installer/install.sh -o /tmp/install.sh && sudo bash /tmp/install.sh --upgrade
```

- **Auto-check**: Checks for new versions at startup and prints the upgrade command when one is available
- **Disable auto-check**: Set `"update": { "enabled": false }` in `config.json`
- **Docker environment**: Suggests updating via `docker pull`
- **Windows**: Prints the latest release link; replace `sas.exe` manually
- **Legacy deployments**: For manual installs or versions before v1.0.5, see the "Legacy deployment upgrades" section in [SAS OTA Update](docs/V4.0%20SAS%20OTA%20Update.md)

---

## Testing

The `test-case/` directory contains integration test tools and scripts:

| Tool/Script | Purpose |
|-------------|---------|
| `FingerprintTool/` | Certificate fingerprint calculation tool |
| `HttpChecker/` | HTTP auth request simulator |
| `run-test.ps1` | Positive tests (valid cert passes auth) |
| `run-test-negative.ps1` | Negative tests (invalid/expired certs rejected) |
| `run-user-sim.ps1` | User simulation test |
| `send-auth.ps1` | Send single auth request |

Run tests:

```powershell
cd test-case
./run-test.ps1
./run-test-negative.ps1
```

---

## Directory Structure

```
fmo-server-authorizer-service/
├── src/                            ← Source code
│   ├── Sas.csproj                  ← Project file (.NET 10.0)
│   ├── Program.cs                  ← Entry: CLI parsing + interactive config + startup
│   ├── Server/                     ← HTTP listener and rate limiting
│   │   ├── HttpServer.cs           ← /auth endpoint
│   │   └── AuthRateLimiter.cs      ← Global rate limit + callsign breaker
│   ├── Messages/                   ← HTTP auth payload DTOs
│   ├── Trust/                      ← Certificate verification + CRL management
│   │   ├── RootCaStore.cs          ← Root CA loading
│   │   ├── CertVerifier.cs         ← Certificate chain verification
│   │   └── CrlManager.cs           ← CRL download/cache/revocation check
│   ├── Auth/                       ← Auth processing + ACL
│   │   ├── HttpAuthHandler.cs      ← Core auth logic
│   │   ├── AuthRequestContext.cs   ← Request context (request ID / archive fields)
│   │   ├── CallsignValidator.cs    ← Callsign format and length validation
│   │   ├── HttpProofVerifier.cs    ← Ed25519 signature verification
│   │   ├── AclStore.cs             ← Role permissions (super/admin/user)
│   │   └── EmqxResponseTemplate.cs ← EMQX response format
│   ├── certs/                      ← Cert data structures + Ed25519 + Base64Url
│   ├── Logging/                    ← Logging and login archive
│   │   ├── Logger.cs               ← Console logging
│   │   ├── LogSafe.cs              ← Log field escaping
│   │   └── AuthArchive.cs          ← Per-callsign login payload archive
│   └── builtin/                    ← Built-in data
│       ├── roots/bg5esn.json       ← Built-in Root CA
│       └── roles/                  ← Role permission definitions (super/admin/user)
├── scripts/
│   ├── publish.ps1                 ← Multi-platform build & package
│   ├── install.sh                  ← Linux/macOS install & upgrade script
│   ├── uninstall.sh                ← Linux/macOS uninstall script
│   └── install.ps1                 ← Windows install script
├── config/
│   └── config.example.json         ← Example configuration
├── test-case/                      ← Integration tests
├── docs/                           ← Detailed documentation
├── Sas.sln                         ← Visual Studio solution
└── README.md
```

### Runtime Directory

```
~/.sas/
├── config.json            ← Configuration (single source)
├── roots/                 ← Root CA certificates
│   └── bg5esn.json
├── roles/                 ← Role permission definitions
│   ├── super.json
│   ├── admin.json
│   └── user.json
├── crl/                   ← CRL cache (keyed by certificate fingerprint; refreshed periodically)
│   ├── root-BG5ESN-1a2b3c4d5e6f7890/
│   │   ├── root.json
│   │   └── meta.json
│   └── intermediate-bd4wpw-7f8e9d0c1b2a3456/
│       ├── intermediate.json
│       └── meta.json
└── archive/               ← Login payload archive (per callsign/day)
    └── BG6VMZ/
        └── 2026-11-18.jsonl
```

CRL cache directories are keyed by certificate fingerprint (`{type}-{safeName}-{fp16}`). Legacy `crl/{sn}/` caches are ignored and fetched again. With `crl.mode=strict`, authentication is denied from startup until the first CRL fetch succeeds; monitor the log for `Root CRL updated`, or start in `soft` mode to warm the cache before switching to `strict`.

> The layout above is the default when `--config` / `--roots-dir` / `--archive-dir` are not specified. The official installer uses `/etc/fmo-sas/config.json` for configuration (macOS: `/usr/local/etc/fmo-sas/config.json`) and the running user's `~/.sas` for data (root: `/root/.sas` on Linux, `/var/root/.sas` on macOS). When `sas` runs from the standard install directory, it automatically reads the system config; other locations or a missing system config fall back to `~/.sas`.

### Directory rules for the official installer

| Purpose | Linux | macOS |
|---------|-------|-------|
| Program | `/opt/fmo-sas` | `/usr/local/opt/fmo-sas` |
| Configuration | `/etc/fmo-sas/config.json` | `/usr/local/etc/fmo-sas/config.json` |
| Data | `/root/.sas` | `/var/root/.sas` |

- Services always pass `--config` explicitly; upgrades only replace the program directory (`sas` and `builtin/`).
- The data directory is the running user's `~/.sas`; for root this is `/root/.sas` on Linux and `/var/root/.sas` on macOS.
- Upgrades never migrate data; uninstalling preserves `~/.sas`.
- If both `~/.sas/config.json` and the system config exist, the installer/upgrade prints a warning that the former is not in effect.

`fp16` is the first 16 hex characters (64 bits) of the SHA-256 fingerprint and keeps directory names readable alongside `safeName`. Real deployments have very few CAs, so collisions can be ignored; even if two directories collide, every CRL is still verified with `VerifyBy` before use, so a mismatched cache is never trusted and one CA's revocation state cannot leak into another.

Intermediate certificates only appear in login payloads, so `CrlManager` cannot know or prefetch all Intermediate CRLs at startup. In `soft` mode, the first request that introduces an Intermediate with no local cache is allowed while the CRL is fetched in the background; later requests hit the cache. `crl.mode=strict` should be used, or the cache directory pre-populated, when revocation must be enforced from the first request.

---

## Troubleshooting

| Symptom | Check |
|---------|-------|
| Exits immediately after start | Run `sas --help` to verify arguments; check for missing required fields |
| `Roots directory not found` | Root CA not installed, verify built-in certs exist |
| `Root CA self-signature failed` | Certificate file corrupted, re-obtain |
| `curl` returns empty or connection refused | Check if port 8080 is blocked by firewall |
| CRL refresh 404 | Expected in `soft` mode and does not affect operation; in `strict` mode authentication is denied until the CRL is published and fetched |
| Authentication consistently returns deny | Check certificate chain completeness, expiration, or revocation; use the log `req` ID to locate the full payload in the archive |
| Archive directory is empty | Check `archive.enabled`; only requests whose password JSON can be decoded are archived |

---

## Deployment Notes

1. **No Sensitive Data**: All fields in `config.json` are public information (callsigns, certificate fingerprints, network addresses, etc.) — no private keys or passwords are stored. Security depends on the private key held by the device.
2. **Internal Deployment**: The HTTP endpoint should listen on `127.0.0.1` or internal addresses and should not be exposed directly to the public internet.
3. **Configuration Source**: After initial setup, configuration can be modified by editing `config.json` (restart to apply) or by re-launching with CLI arguments.
4. **Upgrades**: Use the official installer to overwrite the program files; configuration and data directories are preserved (or disable auto-check with `update.enabled = false`).
5. **Device Side**: FMO device firmware must use SAS HTTP authenticator mode (carrying certificate information in username/password during MQTT CONNECT).
6. **Login Archive**: Successful logins store full payloads; failed logins store summaries by default. Archive files contain the certificate chain and proof signatures (no private keys) and are intended for auditing and troubleshooting. Access to the archive directory should be restricted, and `archive.retentionDays`, `archive.maxFileBytes`, and `archive.maxRecordBytes` should be adjusted as needed.
7. **Entry Protection**: `username` is limited to 32 UTF-8 bytes and callsign characters only. The default global rate limit is 600 requests/minute. A callsign breaker only counts failures after certificate chain verification, so early spoofed failures cannot affect legitimate users. These thresholds can be tuned in `http.rateLimit`.

---

## Related Documentation

- [SAS HTTP Authentication](docs/V4.0%20SAS%20HTTP%20Authentication.md)
- [SAS Development Guide](docs/V4.0%20SAS.NET%20Development.md)
- [SAS OTA Update](docs/V4.0%20SAS%20OTA%20Update.md)
- [V4 Signatures & Certificates Protocol](docs/V4.0%20Protocol%20-%20Signatures%20%26%20Certificates.md)
- [V4 Root CRL Format](docs/V4.0%20Protocol%20Root%20CRL%20Formate.md)
- [V4 Intermediate CRL Format](docs/V4.0%20Protocol%20Intermediate%20CRL%20Formate.md)

---

## License

This project is licensed under the [GPL-3.0](LICENSE) License.
