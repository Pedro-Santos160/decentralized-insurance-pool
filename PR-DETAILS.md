## Overview

This PR introduces the mutual insurance manager, a community-based insurance platform enabling members to pool resources for mutual coverage through automated claims processing and parametric triggers.

## Changes

### Smart Contract: mutual-insurance-manager

**Community Insurance Pools**
- Create and manage community insurance pools
- Risk-based premium calculation
- Member enrollment with coverage periods
- Pool balance and member tracking

**Claims Management**
- File claims with evidence submission
- Community voting on claim validity
- Oracle-based parametric trigger verification
- Automated payout processing

**Risk Assessment**
- Three-tier risk levels (low, medium, high)
- Dynamic premium calculation based on risk
- Member history tracking
- Actuarial data collection

**Governance & Control**
- Pool admin management
- Status control (active, suspended, closed)
- Oracle authorization system
- Community-driven decision making

## Technical Implementation

### Data Structures
- **insurance-pools**: Pool configurations and balances
- **pool-members**: Member enrollments and coverage
- **claims**: Claim submissions with status tracking
- **claim-votes**: Community voting records
- **pool-oracles**: Authorized oracle registry
- **member-history**: Premium and payout totals

### Key Functions

**Public Functions:**
- `create-pool`: Initialize insurance pools
- `join-pool`: Enroll with risk assessment
- `file-claim`: Submit claims with evidence
- `vote-on-claim`: Community validation
- `verify-trigger`: Oracle parametric verification
- `process-claim`: Admin claim approval and payout
- `update-pool-status`: Pool lifecycle management
- `add-oracle`: Authorize oracles
- `leave-pool`: Exit after coverage period

**Read-Only Functions:**
- `get-pool`, `get-membership`, `get-claim`: Retrieve records
- `get-claim-votes`: View voting results
- `get-member-history`: Track premiums and payouts
- `get-pool-count`, `get-claim-count`: System metrics
- `get-total-premiums`, `get-total-claims-paid`: Platform statistics
- `is-pool-member`: Check membership status
- `check-oracle-status`: Verify oracle authorization

### Security Features
- Admin-only claim processing
- Oracle verification required for payouts
- Balance checks before payouts
- Coverage period enforcement
- Community voting transparency
- Immutable claim records

## Use Cases

- Crop insurance with weather triggers
- Natural disaster mutual aid
- Health insurance cooperatives
- Travel insurance pools
- Micro-insurance for underserved communities
- Peer-to-peer risk sharing

## Future Enhancements

- Automated premium payments
- Advanced actuarial models
- Multi-oracle consensus
- Reinsurance mechanisms
- Mobile app integration
