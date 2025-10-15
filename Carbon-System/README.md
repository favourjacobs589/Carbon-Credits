# Carbon Credit Verification Platform

## Overview

A decentralized smart contract system built on the Stacks blockchain that enables landowners to track carbon sequestration on their properties, receive third-party verification from authorized validators, and earn STX token rewards based on verified carbon capture performance.

## Core Features

### Land Parcel Registration
- Register land parcels with geographic coordinates and ecosystem classifications
- Support for multiple ecosystem types with varying reward multipliers
- Active/inactive status management for enrolled properties

### Carbon Measurement Tracking
- Record carbon sequestration measurements using approved methodologies
- Time-series data storage for historical trend analysis
- Multiple measurement methods supported including soil sampling, remote sensing, laboratory analysis, field measurement, and drone surveys

### Third-Party Verification
- Authorized verifier system for measurement validation
- Verifier approval and revocation capabilities
- Performance tracking and earnings for validators

### Reward System
- Dynamic reward calculation based on multiple factors
- Ecosystem-specific multipliers for environmental value
- Quality bonuses for tracking duration and consistency
- Time-weighted performance factors
- Minimum sequestration rate requirements

## Ecosystem Types and Multipliers

The platform supports five ecosystem classifications with different base multipliers:

- **Forest**: 150% base multiplier
- **Wetland**: 125% base multiplier
- **Grassland**: 110% base multiplier
- **Agricultural**: 105% base multiplier
- **Mixed**: 100% base multiplier

Additional performance bonuses of 20% apply when annual sequestration rates exceed double the minimum threshold.

## Key Parameters

- **Minimum Sequestration Rate**: 5 units per year
- **STX Reward per Carbon Ton**: 1,000 STX
- **Verifier Payment**: 50 STX per verification
- **Maximum Area per Parcel**: 1,000,000 hectares
- **Maximum Carbon per Hectare**: 10,000 units

## Public Functions

### Landowner Functions

#### register-land-parcel
```clarity
(register-land-parcel (lat int) (lon int) (area uint) (eco-type (string-ascii 50)))
```
Registers a new land parcel for carbon tracking. Latitude and longitude are provided in micro-degrees (multiply by 1,000,000). Returns the assigned parcel ID.

#### record-measurement
```clarity
(record-measurement (parcel-id uint) (carbon-amount uint) (method-name (string-ascii 100)))
```
Records a carbon measurement for a registered parcel. Only the parcel owner can submit measurements. Returns the assigned measurement ID.

#### calculate-rewards
```clarity
(calculate-rewards (parcel-id uint))
```
Calculates earned rewards based on verified measurements and performance metrics. Updates pending rewards for the landowner. Returns detailed reward calculation breakdown.

#### claim-rewards
```clarity
(claim-rewards)
```
Distributes accumulated pending rewards to the calling landowner. Transfers STX tokens from the reward pool to the owner's address.

#### deactivate-parcel
```clarity
(deactivate-parcel (parcel-id uint))
```
Deactivates a land parcel from active tracking. Only the parcel owner can perform this action.

### Verifier Functions

#### verify-measurement
```clarity
(verify-measurement (measurement-id uint))
```
Validates a carbon measurement. Only approved verifiers can perform verification. Verifiers earn payment for each successful verification.

### Administrative Functions

#### approve-verifier
```clarity
(approve-verifier (verifier-address principal))
```
Grants verification authority to a qualified validator. Only the contract owner can approve verifiers.

#### revoke-verifier
```clarity
(revoke-verifier (verifier-address principal))
```
Removes verification authority from a validator. Only the contract owner can revoke verifiers.

#### fund-reward-pool
```clarity
(fund-reward-pool (amount uint))
```
Adds STX tokens to the reward pool for distribution to landowners. Anyone can fund the pool.

#### emergency-withdraw
```clarity
(emergency-withdraw (amount uint))
```
Emergency function for contract administrator to withdraw funds from the reward pool. Only the contract owner can execute.

## Read-Only Functions

### get-parcel-info
```clarity
(get-parcel-info (parcel-id uint))
```
Returns complete information about a registered land parcel including owner, coordinates, area, ecosystem type, and status.

### get-measurement-info
```clarity
(get-measurement-info (measurement-id uint))
```
Returns detailed information about a carbon measurement including verification status and methodology.

### get-verifier-info
```clarity
(get-verifier-info (verifier principal))
```
Returns verifier credentials including activity status, verification count, and total earnings.

### get-reward-info
```clarity
(get-reward-info (owner principal))
```
Returns landowner reward summary including total earned, last claim timestamp, and pending amount.

### get-platform-stats
```clarity
(get-platform-stats)
```
Returns overall system statistics including total parcels, measurements, carbon captured, and reward pool balance.

### get-performance-analysis
```clarity
(get-performance-analysis (parcel-id uint))
```
Provides comprehensive analysis of property carbon performance including baseline and current measurements, annual rate, verified count, and quality metrics.

### estimate-rewards
```clarity
(estimate-rewards (parcel-id uint))
```
Estimates potential rewards for a parcel without modifying state. Useful for projecting earnings before claiming.

## Reward Calculation

Rewards are calculated using a multi-factor formula:

```
Base Reward = Annual Rate × Area × STX per Ton
Quality Factor = 100 + min(25, Duration / 5256 blocks)
Ecosystem Factor = Base Multiplier + Performance Bonus
Time Factor = min(200, max(50, Block Difference / 2628))

Total Reward = (Base Reward × Quality Factor × Ecosystem Factor × Time Factor) / 1,000,000
```

### Factors Explained

- **Annual Rate**: Carbon sequestration per hectare per year
- **Quality Factor**: Bonus based on tracking duration (up to 25% over time)
- **Ecosystem Factor**: Multiplier based on ecosystem type and performance
- **Time Factor**: Weight based on time elapsed between measurements

## Error Codes

- **ERR-NOT-AUTHORIZED (100)**: Caller lacks permission for the operation
- **ERR-LAND-PARCEL-NOT-FOUND (101)**: Specified parcel does not exist
- **ERR-LAND-PARCEL-EXISTS (102)**: Parcel ID already registered
- **ERR-INVALID-DATA (103)**: Input data validation failed
- **ERR-MEASUREMENT-NOT-FOUND (104)**: Specified measurement does not exist
- **ERR-VERIFIER-NOT-APPROVED (105)**: Verifier is not authorized
- **ERR-ALREADY-VERIFIED (106)**: Measurement already has verification
- **ERR-INSUFFICIENT-BALANCE (107)**: Insufficient funds in reward pool
- **ERR-INVALID-TIMEFRAME (108)**: Time period does not meet requirements
- **ERR-CALCULATION-FAILED (109)**: Reward calculation error
- **ERR-COORDINATES-OUT-OF-RANGE (110)**: Geographic coordinates invalid

## Coordinate System

Geographic coordinates use micro-degree precision:
- Latitude range: -90,000,000 to 90,000,000 (representing -90° to +90°)
- Longitude range: -180,000,000 to 180,000,000 (representing -180° to +180°)

To convert standard coordinates: multiply by 1,000,000

Example: 40.7128° N, 74.0060° W becomes (40712800, -74006000)

## Measurement Methods

Approved methodologies for carbon measurement:
- **soil-sampling**: Direct soil core analysis
- **remote-sensing**: Satellite or aerial imagery analysis
- **laboratory-analysis**: Controlled laboratory testing
- **field-measurement**: On-site field surveys
- **drone-survey**: Unmanned aerial vehicle assessments

## Usage Workflow

1. **Registration**: Landowner registers their property with coordinates and ecosystem type
2. **Baseline Measurement**: Landowner records initial carbon measurement
3. **Verification**: Approved verifier validates the measurement
4. **Ongoing Tracking**: Landowner submits periodic measurements over time
5. **Continued Verification**: Verifiers validate subsequent measurements
6. **Reward Calculation**: System calculates rewards based on verified improvement
7. **Claim Rewards**: Landowner claims accumulated rewards

## Security Considerations

- Only parcel owners can submit measurements for their properties
- Verifiers cannot verify measurements they submitted themselves
- Measurements require verification before contributing to rewards
- Minimum time periods required between baseline and current measurements
- Contract owner has emergency withdrawal capability
- Verifier approval can be revoked by contract owner

## Best Practices

### For Landowners
- Submit regular measurements to build comprehensive tracking history
- Use consistent measurement methodologies for comparability
- Maintain active parcel status for reward eligibility
- Allow sufficient time between measurements for meaningful sequestration rates

### For Verifiers
- Thoroughly validate measurement data before verification
- Maintain professional independence from measured properties
- Build verification history for platform credibility

### For Platform Operators
- Maintain adequate reward pool balance for distribution
- Carefully vet verifiers before approval
- Monitor platform statistics for system health
- Use emergency functions only when necessary

## Technical Requirements

- Stacks blockchain compatible wallet
- STX tokens for transactions and reward pool funding
- Understanding of Clarity smart contract interactions