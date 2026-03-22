# Gallery — Fine Art Provenance and Authenticity Chain

A Clarity smart contract deployed on the Stacks blockchain that establishes an immutable, unbroken record of fine art ownership, exhibition history, conservation work, formal appraisals, and authenticity certification. Every state change is anchored to a Stacks block height, creating a tamper-proof timeline that follows each artwork from first registration to the present day.

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Architecture](#architecture)
  - [Roles](#roles)
  - [Artwork Statuses](#artwork-statuses)
  - [Condition Grades](#condition-grades)
  - [System Limits](#system-limits)
- [Data Structures](#data-structures)
- [Contract Functions](#contract-functions)
  - [Role Management](#role-management)
  - [Artwork Registration](#artwork-registration)
  - [Ownership Transfer](#ownership-transfer)
  - [Exhibition Management](#exhibition-management)
  - [Conservation Records](#conservation-records)
  - [Appraisals](#appraisals)
  - [Authenticity Certificates](#authenticity-certificates)
  - [Status and Metadata Updates](#status-and-metadata-updates)
  - [Read-Only Functions](#read-only-functions)
- [Error Reference](#error-reference)
- [Installation](#installation)
- [Testing](#testing)
- [Deployment](#deployment)
- [Security Considerations](#security-considerations)

---

## Overview

Provenance fraud is one of the most persistent problems in the fine art market. Gallery solves this by recording every meaningful event in an artwork's life — who owned it, where it was exhibited, what conservation work was performed, how it was appraised, and whether it carries a valid authenticity certificate — directly on-chain. Because Stacks block heights serve as timestamps, the entire history is ordered, auditable, and cannot be retroactively altered.

The contract is role-gated. Only authorised registrars may register artworks and record exhibitions; only authorised conservators may add conservation records; only authorised appraisers may submit valuations. Ownership transfers are two-step: the current owner proposes, and the recipient must explicitly accept, preventing accidental or malicious transfers.

---

## Features

- Immutable artwork registry with full descriptive metadata and a SHA-256 hash linking to an off-chain provenance document
- Complete, indexed ownership lineage with acquisition and relinquishment block heights and optional sale price in micro-STX
- Two-step ownership transfer flow (initiate / accept / cancel)
- Exhibition history with open and closed states, keyed per artwork and globally
- Conservation and restoration records with before/after condition grades that automatically update the artwork's current condition
- Formal appraisal records submitted by permissioned appraisers
- On-chain authenticity certificate anchored to a SHA-256 hash of the signed off-chain document
- Status tracking for active, stolen, lost, and destroyed artworks
- Updatable off-chain provenance document hash
- Role-based access control managed exclusively by the contract owner
- Compact artwork summary read-only function for efficient front-end queries

---

## Architecture

### Roles

Three roles exist beneath the contract owner. The contract owner implicitly satisfies all three role checks.

| Role constant | ID | Capabilities |
|---|---|---|
| `ROLE-REGISTRAR` | `u1` | Register artworks, record and close exhibitions, issue authenticity certificates, update artwork status, update provenance hash |
| `ROLE-CONSERVATOR` | `u2` | Add conservation and restoration records |
| `ROLE-APPRAISER` | `u3` | Submit formal appraisal valuations |

### Artwork Statuses

| Constant | Value | Meaning |
|---|---|---|
| `STATUS-ACTIVE` | `u1` | Artwork is in normal circulation |
| `STATUS-STOLEN` | `u2` | Artwork has been reported stolen; transfers are blocked |
| `STATUS-LOST` | `u3` | Artwork location is unknown |
| `STATUS-DESTROYED` | `u4` | Artwork no longer exists |

### Condition Grades

Condition is recorded on a 1–5 integer scale used in both the artwork record and conservation records.

| Constant | Value |
|---|---|
| `CONDITION-POOR` | `u1` |
| `CONDITION-FAIR` | `u2` |
| `CONDITION-GOOD` | `u3` |
| `CONDITION-VERY-GOOD` | `u4` |
| `CONDITION-EXCELLENT` | `u5` |

### System Limits

| Limit | Value |
|---|---|
| Maximum ownership records per artwork | `200` |
| Maximum exhibition records per artwork | `100` |
| Maximum conservation records per artwork | `200` |

---

## Data Structures

| Map / Var | Key | Purpose |
|---|---|---|
| `next-artwork-id` | — | Auto-incrementing artwork ID counter |
| `next-exhibition-id` | — | Auto-incrementing exhibition ID counter |
| `next-conservation-id` | — | Auto-incrementing conservation ID counter |
| `roles` | `{ principal, role }` | Tracks active role assignments |
| `artworks` | `{ artwork-id }` | Core artwork metadata and running counters |
| `ownership-history` | `{ artwork-id, index }` | Indexed ownership lineage entries |
| `pending-transfers` | `{ artwork-id }` | In-flight two-step transfer proposals |
| `exhibitions` | `{ exhibition-id }` | Global exhibition records |
| `artwork-exhibitions` | `{ artwork-id, index }` | Maps artwork-local indices to global exhibition IDs |
| `conservation-records` | `{ conservation-id }` | Global conservation records |
| `artwork-conservation` | `{ artwork-id, index }` | Maps artwork-local indices to global conservation IDs |
| `appraisals` | `{ artwork-id, index }` | Indexed appraisal records per artwork |
| `appraisal-count` | `{ artwork-id }` | Running appraisal count per artwork |
| `authenticity-certs` | `{ artwork-id }` | One authenticity certificate per artwork |

---

## Contract Functions

### Role Management

#### `grant-role`

```
(grant-role (who principal) (role uint)) -> (response bool uint)
```

Grants one of the three named roles to a principal. Only the contract owner may call this function.

| Parameter | Type | Description |
|---|---|---|
| `who` | `principal` | The address to receive the role |
| `role` | `uint` | `u1` (registrar), `u2` (conservator), or `u3` (appraiser) |

Returns `(ok true)` on success. Fails with `ERR-NOT-AUTHORIZED` if the caller is not the contract owner, or `ERR-INVALID-PARAMS` if the role identifier is not one of the three valid values.

---

#### `revoke-role`

```
(revoke-role (who principal) (role uint)) -> (response bool uint)
```

Revokes a previously granted role from a principal. Only the contract owner may call this function. Setting a role to inactive does not delete historical records created by that principal.

| Parameter | Type | Description |
|---|---|---|
| `who` | `principal` | The address from which the role is removed |
| `role` | `uint` | The role to revoke |

Returns `(ok true)` on success. Fails with `ERR-NOT-AUTHORIZED` if the caller is not the contract owner.

---

### Artwork Registration

#### `register-artwork`

```
(register-artwork
  (title           (string-ascii 128))
  (artist          (string-ascii 64))
  (creation-year   uint)
  (medium          (string-ascii 64))
  (dimensions      (string-ascii 64))
  (edition         (string-ascii 32))
  (provenance-hash (buff 32))
  (initial-owner   principal)
  (condition       uint)
  (notes           (string-ascii 256))
) -> (response uint uint)
```

Registers a new artwork and writes the genesis ownership record. Only registrars may call this function. The `provenance-hash` parameter should be the SHA-256 digest of an external provenance document (certificate of authenticity, purchase invoice, prior auction records, etc.).

| Parameter | Type | Description |
|---|---|---|
| `title` | `string-ascii 128` | Title of the artwork; must not be empty |
| `artist` | `string-ascii 64` | Name of the artist; must not be empty |
| `creation-year` | `uint` | Year the artwork was created |
| `medium` | `string-ascii 64` | Medium or technique (e.g. "oil on canvas") |
| `dimensions` | `string-ascii 64` | Physical dimensions (e.g. "120cm x 80cm") |
| `edition` | `string-ascii 32` | Edition descriptor (e.g. "1/1", "3/10", "unique") |
| `provenance-hash` | `buff 32` | SHA-256 of the supporting off-chain provenance document |
| `initial-owner` | `principal` | Stacks address of the first registered owner |
| `condition` | `uint` | Initial condition grade, `u1`–`u5` |
| `notes` | `string-ascii 256` | Free-text notes attached to the genesis ownership record |

Returns `(ok artwork-id)` where `artwork-id` is the auto-assigned identifier. Fails with `ERR-NOT-REGISTRAR`, `ERR-INVALID-PARAMS`.

---

### Ownership Transfer

Transfers are two-step to guard against mis-addressed transactions. The current owner opens a proposal; only the named recipient can finalise it.

#### `initiate-transfer`

```
(initiate-transfer
  (artwork-id uint)
  (to         principal)
  (price-ustx uint)
  (notes      (string-ascii 256))
) -> (response bool uint)
```

Proposes a transfer of ownership to another principal. The artwork must be in `STATUS-ACTIVE`, there must be no existing pending transfer, and the ownership history limit must not have been reached. The sale price may be set to `u0` to indicate an undisclosed price, a gift, or an inheritance.

| Parameter | Type | Description |
|---|---|---|
| `artwork-id` | `uint` | ID of the artwork to transfer |
| `to` | `principal` | Intended new owner |
| `price-ustx` | `uint` | Sale price in micro-STX (`u0` = undisclosed) |
| `notes` | `string-ascii 256` | Free-text notes to attach to the new ownership record |

Returns `(ok true)`. Fails with `ERR-ARTWORK-NOT-FOUND`, `ERR-NOT-OWNER`, `ERR-ARTWORK-STOLEN`, `ERR-SAME-OWNER`, `ERR-TRANSFER-PENDING`, `ERR-MAX-REACHED`.

---

#### `accept-transfer`

```
(accept-transfer (artwork-id uint)) -> (response bool uint)
```

Called by the intended recipient to finalise the pending transfer. Stamps the current block height as the relinquishment block on the outgoing owner's record, creates a new indexed ownership entry for the caller, updates the artwork's current owner, and removes the pending transfer.

| Parameter | Type | Description |
|---|---|---|
| `artwork-id` | `uint` | ID of the artwork being accepted |

Returns `(ok true)`. Fails with `ERR-ARTWORK-NOT-FOUND`, `ERR-NO-PENDING-TRANSFER`, `ERR-NOT-AUTHORIZED` (if caller is not the named recipient).

---

#### `cancel-transfer`

```
(cancel-transfer (artwork-id uint)) -> (response bool uint)
```

Removes the pending transfer proposal. Only the principal who initiated the transfer may cancel it.

| Parameter | Type | Description |
|---|---|---|
| `artwork-id` | `uint` | ID of the artwork whose pending transfer is being cancelled |

Returns `(ok true)`. Fails with `ERR-NO-PENDING-TRANSFER`, `ERR-NOT-AUTHORIZED`.

---

### Exhibition Management

#### `record-exhibition`

```
(record-exhibition
  (artwork-id  uint)
  (venue       (string-ascii 128))
  (start-block uint)
  (notes       (string-ascii 256))
) -> (response uint uint)
```

Creates a new exhibition record linked to the artwork. Only registrars may call this function. The exhibition is created in an open state (`end-block = u0`); call `close-exhibition` to mark it complete.

| Parameter | Type | Description |
|---|---|---|
| `artwork-id` | `uint` | ID of the exhibited artwork |
| `venue` | `string-ascii 128` | Name and/or location of the exhibiting institution; must not be empty |
| `start-block` | `uint` | Stacks block height at which the exhibition began |
| `notes` | `string-ascii 256` | Free-text notes (curator, catalogue reference, etc.) |

Returns `(ok exhibition-id)`. Fails with `ERR-ARTWORK-NOT-FOUND`, `ERR-NOT-REGISTRAR`, `ERR-INVALID-PARAMS`, `ERR-MAX-REACHED`.

---

#### `close-exhibition`

```
(close-exhibition
  (exhibition-id uint)
  (end-block     uint)
) -> (response bool uint)
```

Marks an open exhibition as closed by recording its end block. The end block must be greater than or equal to the start block. Only registrars may call this function.

| Parameter | Type | Description |
|---|---|---|
| `exhibition-id` | `uint` | Global ID of the exhibition to close |
| `end-block` | `uint` | Stacks block height at which the exhibition ended |

Returns `(ok true)`. Fails with `ERR-EXHIBITION-NOT-FOUND`, `ERR-NOT-REGISTRAR`, `ERR-EXHIBITION-CLOSED`, `ERR-INVALID-PARAMS`.

---

### Conservation Records

#### `add-conservation-record`

```
(add-conservation-record
  (artwork-id       uint)
  (work-type        (string-ascii 64))
  (work-description (string-ascii 256))
  (condition-before uint)
  (condition-after  uint)
  (materials-used   (string-ascii 128))
  (notes            (string-ascii 256))
) -> (response uint uint)
```

Records a conservation or restoration intervention. Only conservators may call this function. After the record is written, the artwork's `condition` field is automatically updated to `condition-after`.

| Parameter | Type | Description |
|---|---|---|
| `artwork-id` | `uint` | ID of the artwork that was treated |
| `work-type` | `string-ascii 64` | Category of work (e.g. "cleaning", "structural repair", "lining"); must not be empty |
| `work-description` | `string-ascii 256` | Detailed description of the treatment |
| `condition-before` | `uint` | Condition grade before treatment, `u1`–`u5` |
| `condition-after` | `uint` | Condition grade after treatment, `u1`–`u5` |
| `materials-used` | `string-ascii 128` | Materials, solvents, or adhesives used |
| `notes` | `string-ascii 256` | Additional notes or references |

Returns `(ok conservation-id)`. Fails with `ERR-ARTWORK-NOT-FOUND`, `ERR-NOT-CONSERVATOR`, `ERR-INVALID-PARAMS`, `ERR-MAX-REACHED`.

---

### Appraisals

#### `add-appraisal`

```
(add-appraisal
  (artwork-id uint)
  (value-ustx uint)
  (notes      (string-ascii 256))
) -> (response uint uint)
```

Records a formal valuation issued by an authorised appraiser. The value must be greater than zero. Multiple appraisals per artwork are supported and indexed sequentially.

| Parameter | Type | Description |
|---|---|---|
| `artwork-id` | `uint` | ID of the appraised artwork |
| `value-ustx` | `uint` | Appraised market value in micro-STX |
| `notes` | `string-ascii 256` | Appraiser's notes, methodology, or market references |

Returns `(ok appraisal-index)` where `appraisal-index` is the zero-based position of this record within the artwork's appraisal list. Fails with `ERR-ARTWORK-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-INVALID-PARAMS`.

---

### Authenticity Certificates

#### `issue-authenticity-cert`

```
(issue-authenticity-cert
  (artwork-id uint)
  (cert-hash  (buff 32))
  (notes      (string-ascii 256))
) -> (response bool uint)
```

Issues or replaces the on-chain authenticity certificate for an artwork. The `cert-hash` must be the SHA-256 digest of the signed certificate document held off-chain. Calling this function a second time on the same artwork replaces the previous certificate entry. Only registrars may call this function.

| Parameter | Type | Description |
|---|---|---|
| `artwork-id` | `uint` | ID of the artwork being certified |
| `cert-hash` | `buff 32` | SHA-256 of the signed off-chain authenticity certificate |
| `notes` | `string-ascii 256` | Additional context (certifying body, date of signing, etc.) |

Returns `(ok true)`. Fails with `ERR-ARTWORK-NOT-FOUND`, `ERR-NOT-REGISTRAR`.

---

### Status and Metadata Updates

#### `update-artwork-status`

```
(update-artwork-status
  (artwork-id uint)
  (new-status uint)
  (notes      (string-ascii 256))
) -> (response bool uint)
```

Updates the status of an artwork. Use this to flag an artwork as stolen, lost, or destroyed. Only registrars may call this function. Note that transfer initiation checks for `STATUS-ACTIVE` and will block attempts to transfer non-active artworks.

| Parameter | Type | Description |
|---|---|---|
| `artwork-id` | `uint` | ID of the artwork to update |
| `new-status` | `uint` | One of `u1` (active), `u2` (stolen), `u3` (lost), `u4` (destroyed) |
| `notes` | `string-ascii 256` | Context for the status change (police report number, incident date, etc.) |

Returns `(ok true)`. Fails with `ERR-ARTWORK-NOT-FOUND`, `ERR-NOT-REGISTRAR`, `ERR-INVALID-PARAMS`.

---

#### `update-provenance-hash`

```
(update-provenance-hash
  (artwork-id      uint)
  (provenance-hash (buff 32))
) -> (response bool uint)
```

Replaces the SHA-256 hash of the off-chain provenance document. Use this when a new or revised provenance document supersedes the previous one. Only registrars may call this function.

| Parameter | Type | Description |
|---|---|---|
| `artwork-id` | `uint` | ID of the artwork to update |
| `provenance-hash` | `buff 32` | SHA-256 of the new off-chain provenance document |

Returns `(ok true)`. Fails with `ERR-ARTWORK-NOT-FOUND`, `ERR-NOT-REGISTRAR`.

---

### Read-Only Functions

All read-only functions are free to call and do not require any role.

| Function | Parameters | Returns | Description |
|---|---|---|---|
| `get-artwork` | `artwork-id uint` | `(optional artwork-tuple)` | Full artwork record including all metadata and counters |
| `get-current-owner` | `artwork-id uint` | `(optional principal)` | Only the current owner principal |
| `get-ownership-record` | `artwork-id uint`, `index uint` | `(optional ownership-tuple)` | A single entry in the ownership lineage by zero-based index |
| `get-pending-transfer` | `artwork-id uint` | `(optional transfer-tuple)` | The pending transfer proposal, if any |
| `get-exhibition` | `exhibition-id uint` | `(optional exhibition-tuple)` | A global exhibition record by its unique ID |
| `get-artwork-exhibition` | `artwork-id uint`, `index uint` | `(optional exhibition-tuple)` | The Nth exhibition associated with an artwork |
| `get-conservation-record` | `conservation-id uint` | `(optional conservation-tuple)` | A global conservation record by its unique ID |
| `get-artwork-conservation-record` | `artwork-id uint`, `index uint` | `(optional conservation-tuple)` | The Nth conservation record associated with an artwork |
| `get-appraisal` | `artwork-id uint`, `index uint` | `(optional appraisal-tuple)` | A specific appraisal record by artwork ID and zero-based index |
| `get-appraisal-count` | `artwork-id uint` | `uint` | Total number of appraisal records for an artwork |
| `get-authenticity-cert` | `artwork-id uint` | `(optional cert-tuple)` | The authenticity certificate for an artwork |
| `get-artwork-summary` | `artwork-id uint` | `(optional summary-tuple)` | Compact summary including counts and cert presence flag |
| `has-role-check` | `who principal`, `role uint` | `bool` | Whether a principal holds a specific role (excluding contract owner elevation) |
| `is-registrar-check` | `who principal` | `bool` | Whether a principal qualifies as a registrar |
| `is-conservator-check` | `who principal` | `bool` | Whether a principal qualifies as a conservator |
| `is-appraiser-check` | `who principal` | `bool` | Whether a principal qualifies as an appraiser |
| `get-next-artwork-id` | — | `uint` | The artwork ID that will be assigned to the next registration |
| `get-next-exhibition-id` | — | `uint` | The exhibition ID that will be assigned next |
| `get-next-conservation-id` | — | `uint` | The conservation ID that will be assigned next |

---

## Error Reference

| Constant | Code | Trigger condition |
|---|---|---|
| `ERR-NOT-AUTHORIZED` | `u100` | Caller is not permitted to perform the action |
| `ERR-ARTWORK-NOT-FOUND` | `u101` | No artwork exists with the given ID |
| `ERR-ARTWORK-EXISTS` | `u102` | Reserved for duplicate detection |
| `ERR-INVALID-PARAMS` | `u103` | One or more parameters fail validation |
| `ERR-NOT-OWNER` | `u104` | Caller is not the current owner of the artwork |
| `ERR-NOT-REGISTRAR` | `u105` | Caller does not hold the registrar role |
| `ERR-NOT-CONSERVATOR` | `u106` | Caller does not hold the conservator role |
| `ERR-TRANSFER-PENDING` | `u107` | A pending transfer already exists for this artwork |
| `ERR-NO-PENDING-TRANSFER` | `u108` | No pending transfer exists for this artwork |
| `ERR-SAME-OWNER` | `u109` | Transfer recipient is the same as the current owner |
| `ERR-EXHIBITION-NOT-FOUND` | `u110` | No exhibition exists with the given ID |
| `ERR-RECORD-NOT-FOUND` | `u111` | Requested record does not exist |
| `ERR-ARTWORK-STOLEN` | `u112` | Artwork status is not active; transfer is blocked |
| `ERR-EXHIBITION-CLOSED` | `u113` | Exhibition already has a recorded end block |
| `ERR-MAX-REACHED` | `u114` | Per-artwork history limit has been reached |

---

## Installation

### Prerequisites

- [Node.js](https://nodejs.org/) v18 or later
- [Clarinet](https://github.com/hirosystems/clarinet) v2 or later

Install Clarinet via the official installer script or through Homebrew on macOS:

```bash
# macOS
brew install clarinet

# Linux / WSL — download the latest binary from the releases page and move it to your PATH
curl -L https://github.com/hirosystems/clarinet/releases/latest/download/clarinet-linux-x64.tar.gz | tar xz
sudo mv clarinet /usr/local/bin/
```

Verify the installation:

```bash
clarinet --version
```

### Project Setup

Create a new Clarinet project and add the contract:

```bash
clarinet new gallery
cd gallery
```

Copy the contract source into the contracts directory:

```bash
cp /path/to/gallery.clar contracts/gallery.clar
```

Open `Clarinet.toml` and confirm the contract is listed under `[contracts]`:

```toml
[contracts.gallery]
path = "contracts/gallery.clar"
```

Check that the contract parses and the project structure is valid:

```bash
clarinet check
```

---

## Testing

Clarinet ships with a Deno-based testing framework. Create a test file at `tests/gallery_test.ts` and run the suite with:

```bash
clarinet test
```

To open an interactive REPL session for manual exploration:

```bash
clarinet console
```

Inside the REPL you can call any public or read-only function directly. Example session:

```
>> (contract-call? .gallery grant-role 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG u1)
(ok true)

>> (contract-call? .gallery register-artwork
     "Untitled No. 3" "Maria Santos" u1998
     "oil on linen" "180cm x 120cm" "1/1"
     0x0000000000000000000000000000000000000000000000000000000000000000
     'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
     u4 "Acquired directly from the artist's studio")
(ok u1)

>> (contract-call? .gallery get-artwork-summary u1)
(some { artwork-id: u1, title: "Untitled No. 3", artist: "Maria Santos", ... })
```

---

## Deployment

### Testnet Deployment

1. Generate or import a Stacks testnet account. The address you use will become the `CONTRACT-OWNER` and cannot be changed after deployment.

2. Fund the account with testnet STX from the [Stacks testnet faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

3. Configure your deployment settings. Create `deployments/testnet.yaml` or use the Clarinet default:

```yaml
id: 1
name: testnet-deployment
network: testnet
stacks-node: "https://stacks-node-api.testnet.stacks.co"
bitcoin-node: "https://blockstream.info/testnet/api"
plan:
  batches:
    - id: 0
      transactions:
        - contract-publish:
            contract-name: gallery
            expected-sender: <YOUR_TESTNET_ADDRESS>
            cost: 10000
            path: contracts/gallery.clar
```

4. Deploy using the Clarinet deployment tool:

```bash
clarinet deployments apply --testnet
```

5. Confirm the deployment on the [Stacks testnet explorer](https://explorer.hiro.so/?chain=testnet) by searching for your contract address.

### Mainnet Deployment

1. Repeat all testnet steps with a funded mainnet Stacks wallet. Ensure you have sufficient STX to cover the contract deployment fee.

2. Replace `--testnet` with `--mainnet` in the deployment command:

```bash
clarinet deployments apply --mainnet
```

3. After deployment, immediately call `grant-role` to assign registrar, conservator, and appraiser roles to the appropriate principals. The contract owner address is permanently set at deployment time.

### Post-Deployment Setup Checklist

- [ ] Verify the contract is visible on the Stacks explorer
- [ ] Grant the `ROLE-REGISTRAR` (`u1`) role to all authorised gallery registration staff
- [ ] Grant the `ROLE-CONSERVATOR` (`u2`) role to all authorised conservation professionals
- [ ] Grant the `ROLE-APPRAISER` (`u3`) role to all authorised appraisers
- [ ] Register initial artworks using `register-artwork` with SHA-256 provenance document hashes
- [ ] Issue authenticity certificates using `issue-authenticity-cert` for artworks with verified documentation
- [ ] Record any historical exhibitions using `record-exhibition` and `close-exhibition`

---

## Security Considerations

**Contract owner key custody.** The `CONTRACT-OWNER` constant is set to `tx-sender` at deployment time. This address has full administrative control over all roles. Protect the private key of the deploying wallet with the same care as a master administrator credential.

**Provenance and certificate hashes.** The contract stores SHA-256 hashes of off-chain documents, not the documents themselves. The integrity guarantee only holds if the off-chain document storage is also secure and the hash-to-document mapping is maintained carefully.

**Stolen artwork transfers.** Transfer initiation checks for `STATUS-ACTIVE`. Setting an artwork to `STATUS-STOLEN` will block new transfer proposals but does not invalidate an already-pending transfer. Cancel any open transfer before flagging an artwork as stolen.

**Immutability of history.** Ownership and conservation records cannot be deleted once written. Ensure data is accurate before submitting transactions, particularly the `initial-owner` parameter on `register-artwork` and condition grades on conservation records.

**Role revocation.** Revoking a role does not retroactively invalidate records created by that principal while the role was active. All historical entries remain part of the permanent chain.

**Capacity limits.** Each artwork supports up to 200 ownership records, 100 exhibition records, and 200 conservation records. Plan accordingly for artworks expected to have very long circulation histories.