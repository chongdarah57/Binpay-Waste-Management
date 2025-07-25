# 🗑️ Binpay - Smart Waste Payment System

A decentralized payment system for verified garbage collection on the Stacks blockchain. Pay per verified waste collection with built-in escrow and reputation tracking.

## 🌟 Features

- 🏠 **Property Owner Registration** - Register as a property owner to post waste collection jobs
- 🚛 **Collector Registration** - Register as a waste collector to accept and complete jobs  
- 💰 **Escrow Payments** - Secure payments held in escrow until job verification
- ✅ **Job Verification** - Property owners verify completed collections before payment release
- 🏆 **Reputation System** - Track user reputation based on completed jobs
- 💸 **Platform Fees** - Automated fee collection for platform sustainability
- 🔒 **Secure Transactions** - All payments handled through smart contract escrow

## 🚀 Quick Start

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Stacks wallet for testing

### Installation

1. Clone the repository
```bash
git clone <repository-url>
cd Binpay
```

2. Check contract syntax
```bash
clarinet check
```

3. Run tests
```bash
clarinet test
```

## 📋 Usage Guide

### 1. User Registration

**Register as Property Owner:**
```clarity
(contract-call? .Binpay register-user u0)
```

**Register as Waste Collector:**
```clarity
(contract-call? .Binpay register-user u1)
```

### 2. Creating Collection Jobs

Property owners can create waste collection jobs:

```clarity
(contract-call? .Binpay create-job u1000000 "123 Main St" "Weekly household waste pickup")
```

Parameters:
- `amount`: Payment amount in microSTX (u1000000 = 1 STX)
- `location`: Pickup location (max 100 characters)
- `description`: Job description (max 200 characters)

### 3. Job Workflow

**🎯 Accept Job (Collectors):**
```clarity
(contract-call? .Binpay accept-job u1)
```

**✅ Complete Job (Collectors):**
```clarity
(contract-call? .Binpay complete-job u1)
```

**🔍 Verify Job (Property Owners):**
```clarity
(contract-call? .Binpay verify-job u1)
```

### 4. Job Management

**Cancel Job (Property Owners):**
```clarity
(contract-call? .Binpay cancel-job u1)
```

## 📊 Reading Contract Data

### Get User Information
```clarity
(contract-call? .Binpay get-user 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

### Get Job Details
```clarity
(contract-call? .Binpay get-job u1)
```

### Check User Balance
```clarity
(contract-call? .Binpay get-user-balance 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

### Platform Statistics
```clarity
(contract-call? .Binpay get-platform-balance)
(contract-call? .Binpay get-platform-fee-rate)
(contract-call? .Binpay get-job-counter)
```

## 🔧 Contract Architecture

### User Types
- **0**: Property Owner
- **1**: Waste Collector

### Job Status Flow
- **0**: Open (Available for collectors)
- **1**: Assigned (Collector accepted job)
- **2**: Completed (Collector finished work)
- **3**: Verified (Property owner confirmed completion)
- **4**: Paid (Payment released to collector)

### Fee Structure
- Default platform fee: 2.5% (250 basis points)
- Fees are automatically deducted from job payments
- Platform owner can adjust fee rates

## 🛡️ Security Features

- ✅ Escrow-based payments
- ✅ Role-based access control
- ✅ Input validation and error handling
- ✅ Overflow protection
- ✅ Authorization checks for all sensitive operations

## 🎮 Testing

The contract includes comprehensive error handling:

- `ERR_UNAUTHORIZED` (u100): User lacks permission
- `ERR_NOT_FOUND` (u101): Resource doesn't exist
- `ERR_ALREADY_EXISTS` (u102): Duplicate registration
- `ERR_INVALID_AMOUNT` (u103): Invalid payment amount
- `ERR_INVALID_STATUS` (u104): Invalid job status
- `ERR_INSUFFICIENT_BALANCE` (u105): Insufficient funds
- `ERR_JOB_NOT_AVAILABLE` (u106): Job cannot be accepted
- `ERR_NOT_ASSIGNED` (u107): User not assigned to job
- `ERR_ALREADY_COMPLETED` (u108): Operation already completed

## 🌱 Future Enhancements

- 📱 Mobile app integration
- 🌍 GPS location verification
- 📸 Photo proof of collection
- 🔔 Notification system
- 📈 Advanced analytics dashboard
- 🏅 Gamification and rewards



