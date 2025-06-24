# 🏦 Tokenized Peer-to-Peer Lending Platform

A decentralized lending platform built on Stacks blockchain using Clarity smart contracts. Enable peer-to-peer lending with programmable interest rates, collateral management, and automated penalty calculations.

## ✨ Features

- 💰 **Deposit & Withdraw**: Manage your lending funds
- 🔒 **Collateral System**: Secure loans with collateral deposits  
- 📋 **Loan Requests**: Create customizable loan requests with interest rates
- 🤝 **P2P Funding**: Direct lender-to-borrower funding
- ⚡ **Dynamic Interest**: Block-based interest calculations
- 🚨 **Penalty System**: Automatic penalties for overdue payments
- 💸 **Liquidation**: Collateral seizure for defaulted loans
- 🏛️ **Platform Fees**: Configurable platform revenue model

## 🚀 Quick Start

### Prerequisites
- Clarinet installed
- Stacks wallet for testing

### Deployment

```bash
clarinet console
```

```bash
clarinet deploy
```

## 📖 Usage Guide

### 💳 Managing Funds

**Deposit STX for lending:**
```clarity
(contract-call? .tokenized-peer-to-peer deposit u1000000)
```

**Withdraw available balance:**
```clarity
(contract-call? .tokenized-peer-to-peer withdraw u500000)
```

**Deposit collateral:**
```clarity
(contract-call? .tokenized-peer-to-peer deposit-collateral u2000000)
```

### 📝 Creating Loan Requests

```clarity
(contract-call? .tokenized-peer-to-peer create-loan-request 
  u1000000    ;; amount (1 STX)
  u1200       ;; interest rate (12% APR)
  u52560      ;; duration (1 year in blocks)
  u1500000    ;; collateral (1.5 STX)
)
```

### 💰 Funding & Repaying Loans

**Fund a loan request:**
```clarity
(contract-call? .tokenized-peer-to-peer fund-loan u1)
```

**Repay loan with interest:**
```clarity
(contract-call? .tokenized-peer-to-peer repay-loan u1)
```

**Liquidate defaulted loan:**
```clarity
(contract-call? .tokenized-peer-to-peer liquidate-loan u1)
```

### 🔍 Checking Information

**View loan request:**
```clarity
(contract-call? .tokenized-peer-to-peer get-loan-request u1)
```

**Check active loan:**
```clarity
(contract-call? .tokenized-peer-to-peer get-active-loan u1)
```

**Get user balance:**
```clarity
(contract-call? .tokenized-peer-to-peer get-user-balance 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

**Calculate total repayment:**
```clarity
(contract-call? .tokenized-peer-to-peer get-total-repayment u1)
```

## ⚙️ Parameters

- **Interest Rate**: 1-50% APR (100-5000 basis points)
- **Duration**: 1 day - 10 years (144 - 5,256,000 blocks)
- **Platform Fee**: Default 2.5% (250 basis points)
- **Grace Period**: 10 days (1,440 blocks) before liquidation
- **Penalty Rate**: 5% APR on over
