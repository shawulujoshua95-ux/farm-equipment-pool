A blockchain-based solution for farmers to collectively own and share expensive farm equipment like tractors, harvesters, and tillers through tokenized ownership and time-slot booking systems.

## Overview

This smart contract enables multiple farmers to purchase fractional ownership stakes in costly agricultural machinery. Each piece of equipment is represented as a pool where farmers can buy ownership tokens proportional to their investment. Token holders can then reserve usage time slots based on their ownership percentage.

## Core Features

### Equipment Pool Management
- Create equipment pools with detailed specifications (model, purchase price, maintenance costs)
- Track total ownership tokens and available shares
- Monitor equipment status and operational hours
- Record maintenance schedules and repair history

### Ownership Token System
- Purchase ownership tokens representing fractional equipment ownership
- Transfer tokens between farmers
- Withdraw ownership by selling tokens back to the pool
- View ownership percentages and token balances

### Time-Slot Booking
- Reserve equipment usage based on ownership percentage
- Daily time-slot allocation system (hourly blocks)
- Prevent double-booking conflicts
- Cancel reservations with advance notice
- Track usage history per farmer

### Financial Management
- Collect maintenance fees from token holders
- Distribute any revenue from external rentals
- Track operational costs and pool balance
- Handle refunds for cancelled reservations

### Equipment Lifecycle
- Mark equipment as active, under maintenance, or retired
- Log maintenance events with cost tracking
- Calculate total operating hours
- Retirement and replacement procedures

## Contract Functions

### Administrative
- `create-equipment-pool`: Initialize new shared equipment
- `update-equipment-status`: Change operational status
- `record-maintenance`: Log maintenance activities
- `set-maintenance-fee`: Adjust monthly maintenance contributions

### Ownership
- `purchase-tokens`: Buy fractional ownership
- `transfer-tokens`: Send tokens to another farmer
- `sell-tokens-back`: Return tokens to pool for refund
- `get-ownership-percentage`: Calculate ownership stake

### Booking
- `reserve-time-slot`: Book equipment for specific date and hours
- `cancel-reservation`: Release a booked time slot
- `check-availability`: View open time slots
- `get-farmer-reservations`: List all bookings for a farmer

### Financial
- `contribute-maintenance`: Pay monthly maintenance fees
- `distribute-rental-income`: Share external rental revenue
- `withdraw-pool-funds`: Remove excess balance (admin)
- `get-pool-balance`: Check available funds

## Use Cases

1. **Small Farm Cooperation**: Five small farms pool resources to buy a $200,000 combine harvester
2. **Seasonal Equipment**: Farmers share equipment only needed during specific seasons
3. **Cost Reduction**: Spread maintenance and storage costs across multiple owners
4. **Usage Fairness**: Automated scheduling prevents conflicts and ensures proportional access
5. **Capital Efficiency**: Reduce individual capital requirements for expensive machinery

## Technical Details

- Built with Clarity smart contract language
- Designed for Stacks blockchain
- No external contract dependencies
- All data stored on-chain for transparency
- Token-based ownership model with time-slot booking logic

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Basic understanding of Clarity language

### Setup
```bash
clarinet check
clarinet test
clarinet console
```

### Example Usage
```clarity
;; Create a new tractor pool
(contract-call? .equipment-pool create-equipment-pool 
  "John Deere 8370R Tractor" 
  u250000 
  u100)

;; Purchase 20% ownership
(contract-call? .equipment-pool purchase-tokens u1 u20)

;; Reserve equipment for harvest day
(contract-call? .equipment-pool reserve-time-slot u1 u20241015 u8 u12)
```

## Benefits

- **Reduced Capital Requirements**: Access expensive equipment without full purchase price
- **Shared Risk**: Maintenance costs and depreciation spread across owners
- **Improved Access**: Smaller farms gain access to modern equipment
- **Transparent Scheduling**: Blockchain-based booking prevents disputes
- **Fair Usage**: Ownership percentage determines access rights
- **Financial Tracking**: All contributions and expenses recorded immutably

## Project Structure

```
farm-equipment-pool/
├── contracts/
│   └── equipment-pool.clar
├── tests/
├── settings/
├── docs/
├── Clarinet.toml
├── package.json
└── README.md
```

## License

MIT License
