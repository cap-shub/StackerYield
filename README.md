# StackerYield

An Automated Market Maker (AMM) that tokenizes Bitcoin stacking rewards, providing synthetic yield derivatives and instant STX liquidity on the Stacks blockchain.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
- [Deployment Guide](#deployment-guide)
- [Security Considerations](#security-considerations)
- [License](#license)

## Overview

StackerYield enables users to tokenize their stacking positions and access instant liquidity without unstacking their STX. The protocol introduces two tokens:

- **sySTX (Synthetic Stacked STX)**: Represents a 1:1 tokenized stacking position
- **YIELD**: Derivative tokens representing accumulated stacking rewards

Users can deposit STX to receive sySTX tokens, which can be traded on the integrated AMM pools for instant liquidity. Stacking rewards accumulate as claimable YIELD tokens that can be redeemed for STX.

## Features

### Core Functionality

- **STX Tokenization**: Deposit STX and receive sySTX tokens at a 1:1 ratio
- **Yield Derivatives**: Claim accumulated stacking rewards as tradeable YIELD tokens
- **Instant Liquidity**: Swap between STX and sySTX through integrated AMM pools
- **Liquidity Provision**: Provide liquidity to earn trading fees

### AMM Mechanics

- Constant product AMM (x * y = k) for STX/sySTX swaps
- 0.3% protocol fee on all swaps (30 basis points)
- Slippage protection for all swap operations
- LP token tracking for liquidity providers

### Staking Features

- Minimum lockup period of approximately 2 weeks (2,016 blocks)
- Yield rate of 0.5% per cycle (~5% APY)
- Cycle length of 2,100 blocks (~2 weeks)
- Accumulated yield tracking per position

### Administrative Controls

- Contract pause functionality for emergency situations
- Treasury funding for yield redemptions
- Owner-only administrative functions

## Technical Specifications

| Parameter | Value | Description |
|-----------|-------|-------------|
| Clarity Version | 3 | Smart contract language version |
| Protocol Fee | 0.3% | Fee on all AMM swaps |
| Min Lockup | 2,016 blocks | Approximately 2 weeks |
| Cycle Length | 2,100 blocks | Yield distribution cycle |
| Yield Rate | 0.5% per cycle | Basis points per cycle |

### Token Definitions

```clarity
(define-fungible-token sySTX)   ;; Synthetic Stacked STX
(define-fungible-token YIELD)   ;; Yield derivative token
```

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller not authorized |
| u101 | ERR-INSUFFICIENT-BALANCE | Insufficient token balance |
| u102 | ERR-INVALID-AMOUNT | Invalid amount specified |
| u103 | ERR-POOL-EMPTY | AMM pool has no liquidity |
| u104 | ERR-SLIPPAGE-TOO-HIGH | Slippage exceeds tolerance |
| u105 | ERR-ALREADY-STAKING | User already has position |
| u106 | ERR-NOT-STAKING | User has no staking position |
| u107 | ERR-LOCKUP-NOT-EXPIRED | Lockup period not completed |
| u108 | ERR-ZERO-AMOUNT | Amount cannot be zero |
| u109 | ERR-INVALID-POOL | Invalid pool identifier |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v1.0.0 or higher
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) (for deployment)
- Node.js v16+ (for testing)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/StackerYield.git
cd StackerYield
```

2. Install Clarinet (if not already installed):
```bash
# macOS
brew install clarinet

# Windows
winget install clarinet

# Linux
curl -L https://github.com/hirosystems/clarinet/releases/download/v1.0.0/clarinet-linux-x64.tar.gz | tar xz
```

3. Verify installation:
```bash
cd StackerYield_contract
clarinet check
```

### Running Tests

```bash
clarinet test
```

### Local Development Console

```bash
clarinet console
```

## Usage Examples

### Depositing STX

Deposit STX to receive sySTX tokens and start earning yield:

```clarity
;; Deposit 1000 STX
(contract-call? .StackerYield deposit-stx u1000000000)
```

### Withdrawing STX

Withdraw STX after the lockup period expires:

```clarity
;; Withdraw 500 STX
(contract-call? .StackerYield withdraw-stx u500000000)
```

### Claiming Yield

Claim accumulated yield as YIELD tokens:

```clarity
(contract-call? .StackerYield claim-yield)
```

### Swapping Tokens

Swap STX for sySTX with slippage protection:

```clarity
;; Swap 100 STX for at least 98 sySTX
(contract-call? .StackerYield swap-stx-for-systx u100000000 u98000000)

;; Swap 100 sySTX for at least 98 STX
(contract-call? .StackerYield swap-systx-for-stx u100000000 u98000000)
```

### Adding Liquidity

Provide liquidity to the STX/sySTX pool:

```clarity
;; Add 1000 STX and 1000 sySTX as liquidity
(contract-call? .StackerYield add-liquidity-stx-systx u1000000000 u1000000000)
```

### Removing Liquidity

Remove liquidity and receive underlying tokens:

```clarity
;; Remove liquidity tokens
(contract-call? .StackerYield remove-liquidity-stx-systx u1000000000)
```

### Redeeming YIELD

Convert YIELD tokens to STX:

```clarity
;; Redeem 100 YIELD for STX
(contract-call? .StackerYield redeem-yield u100000000)
```

### Getting Quotes

Get expected output before swapping:

```clarity
;; Get quote for swapping 100 STX to sySTX
(contract-call? .StackerYield get-stx-to-systx-quote u100000000)

;; Get quote for swapping 100 sySTX to STX
(contract-call? .StackerYield get-systx-to-stx-quote u100000000)
```

## Contract Functions

### Public Functions

#### Staking Operations

| Function | Parameters | Description |
|----------|------------|-------------|
| `deposit-stx` | `(amount uint)` | Deposit STX and receive sySTX tokens |
| `withdraw-stx` | `(amount uint)` | Withdraw STX by burning sySTX (after lockup) |
| `claim-yield` | None | Claim accumulated yield as YIELD tokens |
| `redeem-yield` | `(yield-amount uint)` | Redeem YIELD tokens for STX |

#### AMM Operations

| Function | Parameters | Description |
|----------|------------|-------------|
| `swap-stx-for-systx` | `(stx-amount uint, min-systx-out uint)` | Swap STX for sySTX |
| `swap-systx-for-stx` | `(systx-amount uint, min-stx-out uint)` | Swap sySTX for STX |
| `add-liquidity-stx-systx` | `(stx-amount uint, systx-amount uint)` | Add liquidity to pool |
| `remove-liquidity-stx-systx` | `(liquidity-amount uint)` | Remove liquidity from pool |

#### Administrative Functions

| Function | Parameters | Description |
|----------|------------|-------------|
| `set-paused` | `(paused bool)` | Pause/unpause contract (owner only) |
| `fund-treasury` | `(amount uint)` | Fund treasury for yield redemptions (owner only) |

### Read-Only Functions

| Function | Parameters | Returns |
|----------|------------|---------|
| `get-staking-position` | `(user principal)` | User's staking position details |
| `get-pending-yield` | `(user principal)` | User's claimable yield amount |
| `get-stx-systx-reserves` | None | Current pool reserves |
| `get-stx-to-systx-quote` | `(stx-amount uint)` | Expected sySTX output |
| `get-systx-to-stx-quote` | `(systx-amount uint)` | Expected STX output |
| `get-total-stx-locked` | None | Total STX locked in protocol |
| `get-total-yield-distributed` | None | Total yield distributed |
| `get-treasury-balance` | None | Protocol treasury balance |
| `get-lp-position` | `(user principal, pool string-ascii)` | User's LP position |
| `get-pool-liquidity` | `(pool string-ascii)` | Total pool liquidity |
| `is-contract-paused` | None | Contract pause status |
| `get-systx-balance` | `(account principal)` | Account's sySTX balance |
| `get-yield-balance` | `(account principal)` | Account's YIELD balance |

## Deployment Guide

### Testnet Deployment

1. Configure your Stacks wallet and ensure it has testnet STX:
```bash
stx make_keychain -t > keychain.json
```

2. Deploy the contract:
```bash
clarinet deploy --testnet
```

3. Verify deployment on the [Stacks Explorer](https://explorer.stacks.co/?chain=testnet)

### Mainnet Deployment

1. Ensure thorough testing on testnet
2. Complete security audit
3. Update Clarinet.toml for mainnet configuration
4. Deploy with mainnet credentials:
```bash
clarinet deploy --mainnet
```

### Post-Deployment Setup

1. Fund the treasury for yield redemptions:
```clarity
(contract-call? .StackerYield fund-treasury u10000000000)
```

2. Bootstrap initial liquidity for the AMM pool:
```clarity
(contract-call? .StackerYield add-liquidity-stx-systx u1000000000 u1000000000)
```

## Security Considerations

### Access Control

- Contract owner is set at deployment time (`tx-sender`)
- Administrative functions restricted to contract owner
- Emergency pause mechanism available

### Economic Security

- Minimum lockup period prevents flash loan attacks
- Slippage protection on all swaps
- Protocol fee accumulates in treasury

### Known Limitations

- Fixed yield rate (not dynamically adjusted)
- Single owner model (no multi-sig)
- YIELD redemption depends on treasury balance

### Best Practices

1. **Always use slippage protection**: Set reasonable `min-out` values for swaps
2. **Check pool reserves**: Verify liquidity before large swaps
3. **Monitor lockup periods**: Track when positions become withdrawable
4. **Verify quotes**: Use read-only quote functions before executing swaps

### Audit Status

This contract should undergo a professional security audit before mainnet deployment. Key areas for review:

- Integer overflow/underflow protection
- Reentrancy vectors
- Access control completeness
- Economic attack vectors
- Token accounting accuracy

### Emergency Procedures

If a vulnerability is discovered:

1. Pause the contract immediately:
```clarity
(contract-call? .StackerYield set-paused true)
```

2. Assess the impact and develop a fix
3. Communicate with users through official channels
4. Deploy patched version if necessary

## Contributing

1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass: `clarinet test`
5. Submit a pull request

## License

MIT License - see LICENSE file for details.

## Contact

For questions, issues, or contributions, please open an issue on the GitHub repository.
