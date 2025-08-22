# Factvote

A crowdsourced fake news voting system built on Stacks blockchain using token-based moderation.

## Overview

Factvote enables users to submit news claims for verification and vote on their authenticity using a token-staking mechanism. Users stake tokens to vote, earn rewards for correct votes, and build reputation through accurate fact-checking.

## Core Features

- **Claim Submission**: Submit news articles/claims with token stake (minimum 10 tokens)
- **Voting System**: Vote on claims as "real" or "fake" with token stakes
- **Token Economy**: Earn/lose tokens based on voting accuracy
- **Reputation System**: Build reputation through correct votes
- **Consensus Mechanism**: Claims resolved when 60% threshold reached
- **Time-limited Voting**: 144 block voting period per claim

## Usage

### Submit a Claim
```clarity
(contract-call? .Factvote submit-claim "News headline or claim text" u50)
```

### Vote on a Claim
```clarity
(contract-call? .Factvote vote-on-claim u1 true u20)  ;; Vote "real" with 20 tokens
(contract-call? .Factvote vote-on-claim u1 false u20) ;; Vote "fake" with 20 tokens
```

### Resolve Claims
```clarity
(contract-call? .Factvote resolve-claim u1)
```

### Check User Stats
```clarity
(contract-call? .Factvote get-user-stats 'SP1234...)
```

### Get Claim Information
```clarity
(contract-call? .Factvote get-claim u1)
(contract-call? .Factvote get-claim-status u1)
```

## Token Economy

- **Initial Mint**: Contract owner receives 10,000 tokens
- **Minimum Stake**: 10 tokens for voting/submission
- **Reward Pool**: 1,000 tokens distributed to accurate voters
- **Reputation Scoring**: Percentage of correct votes (0-100)

## Contract Constants

- `VOTING-PERIOD`: 144 blocks (~24 hours)
- `MIN-STAKE`: 10 tokens
- `CONSENSUS-THRESHOLD`: 60% agreement needed
- `REWARD-POOL`: 1,000 tokens for distribution

## Development

### Testing
```bash
npm install
npm test
```

### Contract Compilation
```bash
clarinet check
```

## Contract Functions

### Public Functions
- `submit-claim` - Submit news claim for verification
- `vote-on-claim` - Vote on claim authenticity
- `resolve-claim` - Resolve voting after period ends
- `transfer-tokens` - Transfer tokens between users
- `get-claim` - Retrieve claim data
- `get-user-stats` - Get user token/reputation stats
- `withdraw-earnings` - Withdraw accumulated earnings

### Owner Functions
- `mint-tokens` - Mint new tokens (owner only)
- `slash-malicious-voter` - Remove malicious votes (owner only)
- `emergency-pause` - Emergency contract pause (owner only)

## Security Features

- Minimum stake requirements prevent spam
- One vote per user per claim
- Time-limited voting prevents manipulation
- Owner controls for emergency situations
- Reputation system tracks user accuracy
