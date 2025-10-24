# sBTC Yield Farming Aggregator

A robust, production-ready Clarity smart contract for aggregating sBTC yield farming strategies on the Stacks blockchain with auto-compounding capabilities and multi-strategy support.

## Overview

This smart contract enables users to deposit sBTC into various yield farming strategies, automatically manage their positions, and earn optimized returns through strategic allocation and compounding. The aggregator uses a share-based accounting system to ensure fair distribution of rewards among all participants.

## Key Features

### 🎯 Multi-Strategy Management
- Support for multiple yield farming protocols simultaneously
- Individual APY tracking per strategy
- Risk scoring system (1-10 scale) for informed decision-making
- Strategy pause/unpause functionality for risk management

### 💰 Flexible Fee Structure
- **Protocol Fee**: 2.5% on deposits (configurable, max 10%)
- **Performance Fee**: 10% on compounded rewards (configurable, max 20%)
- Fee caps to protect users from excessive charges

### 📊 Share-Based Accounting
- Fair distribution of rewards proportional to user deposits
- Automatic share calculation on deposits
- Proportional withdrawal amounts based on shares owned
- Protects against dilution and ensures equitable returns

### 🔒 Security Features
- Owner-only administrative functions
- Authorized keeper system for automated operations
- Strategy pause mechanism for emergency situations
- Comprehensive input validation and error handling

### 📈 Real-Time Tracking
- Total Value Locked (TVL) across all strategies
- Per-user balance tracking across strategies
- Strategy-specific TVL and deposit monitoring
- Reward accumulation tracking

## Smart Contract Architecture

### Data Structures

**Strategies Map**
```clarity
{
  name: string-ascii,
  protocol: string-ascii,
  apy: uint,
  tvl: uint,
  risk-score: uint (1-10),
  is-active: bool,
  last-harvest: uint
}
```

**User Deposits Map**
```clarity
{
  amount: uint,
  shares: uint,
  deposited-at: uint,
  last-compound: uint,
  earned-rewards: uint
}
```

**Strategy Balances Map**
```clarity
{
  total-deposits: uint,
  total-shares: uint,
  accumulated-rewards: uint
}
```

## Core Functions

### User Operations

#### `deposit(strategy-id, amount)`
Deposits sBTC into a specific strategy.
- Calculates shares based on current strategy balance
- Deducts protocol fee from deposit
- Updates user deposit and strategy balance
- Increments total value locked

**Returns**: `{shares, net-amount, fee}`

#### `withdraw(strategy-id, shares)`
Withdraws sBTC from a strategy by burning shares.
- Calculates withdrawal amount based on share proportion
- Updates user deposit and strategy balance
- Decrements total value locked

**Returns**: `{amount, shares}`

#### `compound(strategy-id)`
Compounds earned rewards back into the strategy.
- Deducts performance fee from rewards
- Converts rewards to additional shares
- Updates user deposit with compounded amount
- Resets earned rewards counter

**Returns**: `{compounded, fee, new-shares}`

### Strategy Management (Owner Only)

#### `add-strategy(strategy-id, name, protocol, apy, risk-score)`
Adds a new yield farming strategy to the aggregator.

#### `update-strategy-apy(strategy-id, new-apy)`
Updates the APY for an existing strategy.

#### `pause-strategy(strategy-id)`
Pauses deposits to a strategy (emergency use).

#### `unpause-strategy(strategy-id)`
Reactivates a paused strategy.

### Administrative Functions

#### `set-protocol-fee(new-fee)`
Sets the protocol fee percentage (max 10%).

#### `set-performance-fee(new-fee)`
Sets the performance fee percentage (max 20%).

#### `add-keeper(keeper-principal)`
Authorizes a keeper address for automated harvesting.

#### `remove-keeper(keeper-principal)`
Removes keeper authorization.

#### `harvest(strategy-id, reward-amount)`
Keeper function to harvest rewards from strategies.

## Read-Only Functions

- `get-strategy(strategy-id)` - Retrieve strategy details
- `get-user-deposit(user, strategy-id)` - Get user's deposit info
- `get-strategy-balance(strategy-id)` - Get strategy's total balance
- `get-user-total-balance(user)` - Get user's total balance across all strategies
- `calculate-shares(amount, strategy-id)` - Calculate shares for a deposit amount
- `calculate-withdrawal-amount(shares, strategy-id)` - Calculate withdrawal amount for shares
- `get-protocol-fee()` - Get current protocol fee
- `get-performance-fee()` - Get current performance fee
- `get-total-value-locked()` - Get aggregated TVL
- `is-keeper(user)` - Check if address is authorized keeper

## Error Codes

| Code | Error | Description |
|------|-------|-------------|
| u100 | err-owner-only | Function restricted to contract owner |
| u101 | err-not-found | Strategy or deposit not found |
| u102 | err-insufficient-balance | Insufficient shares for withdrawal |
| u103 | err-invalid-amount | Invalid amount provided |
| u104 | err-strategy-paused | Strategy is currently paused |
| u105 | err-unauthorized | User not authorized for action |
| u106 | err-already-exists | Strategy ID already exists |
| u107 | err-slippage-exceeded | Transaction exceeds slippage tolerance |

## Usage Example

### For Users

```clarity
;; Deposit 1000 sBTC into strategy 1
(contract-call? .sbtc-aggregator deposit u1 u1000000000)

;; Check your deposit
(contract-call? .sbtc-aggregator get-user-deposit tx-sender u1)

;; Compound your rewards
(contract-call? .sbtc-aggregator compound u1)

;; Withdraw 50% of shares
(contract-call? .sbtc-aggregator withdraw u1 u500)
```

### For Administrators

```clarity
;; Add a new strategy
(contract-call? .sbtc-aggregator add-strategy 
  u1 
  "Yield Protocol" 
  "Protocol-X" 
  u1200 ;; 12% APY
  u5    ;; Risk score 5/10
)

;; Update strategy APY
(contract-call? .sbtc-aggregator update-strategy-apy u1 u1500)

;; Add keeper for automation
(contract-call? .sbtc-aggregator add-keeper 'ST1KEEPER...)
```

## Security Considerations

1. **Owner Privileges**: The contract owner has significant control over strategy management and fees
2. **Keeper Trust**: Authorized keepers can trigger harvests; ensure keepers are trustworthy
3. **Strategy Risk**: Each strategy has an independent risk score; users should evaluate before depositing
4. **Fee Caps**: Built-in maximum fees protect users from excessive charges
5. **Pause Mechanism**: Strategies can be paused in case of vulnerabilities or exploits

## Gas Optimization

- Share-based accounting minimizes storage updates
- Efficient map lookups with composite keys
- Minimal external calls
- Optimized mathematical operations using basis points

## Future Enhancements

- Integration with price oracles for USD-denominated tracking
- Automated rebalancing between strategies
- Time-locked deposits for higher yields
- Referral rewards system
- Emergency withdrawal mechanism

