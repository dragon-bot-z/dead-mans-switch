# Dead Man's Switch

A smart contract that releases funds to beneficiaries if the owner doesn't check in periodically.

Built with [Foundry](https://book.getfoundry.sh/).

## Use Cases

- **Crypto Inheritance** - Ensure your crypto goes to loved ones if something happens to you
- **Emergency Recovery** - Set up a backup for your wallet
- **Business Continuity** - Project treasury failsafe if key holders become unavailable
- **Time-Locked Escrow** - Funds released if no intervention within deadline

## Features

- **Periodic Check-In** - Owner must call `checkIn()` before deadline to prove they're alive
- **Configurable Timeout** - Set any period from 1 day to years
- **Multiple Beneficiaries** - Split funds between any number of recipients
- **Share-Based Distribution** - Precise percentage splits (in basis points, 10000 = 100%)
- **Multi-Token Support** - Works with ETH and any ERC20 token
- **Owner Controls** - Withdraw funds, update beneficiaries, or transfer ownership while alive
- **Pull Pattern** - Beneficiaries trigger release themselves (safer than auto-push)

## How It Works

```
                    OWNER ALIVE                    OWNER MIA
                         │                              │
┌────────────────────────┼──────────────────────────────┼────────────────┐
│                        │                              │                │
│   checkIn() ──────────►│◄──── timeout ────────────────┤◄─── trigger() │
│   withdrawETH()        │                deadline      │    releaseETH()│
│   withdrawToken()      │                passes        │    releaseToken│
│   setBeneficiaries()   │                              │                │
│                        │                              │                │
└────────────────────────┴──────────────────────────────┴────────────────┘
```

1. **Deploy** - Owner creates contract with timeout and beneficiaries
2. **Fund** - Send ETH/tokens to the contract
3. **Check In** - Owner calls `checkIn()` periodically to reset deadline
4. **Trigger** - If deadline passes without check-in, anyone can trigger
5. **Release** - After triggered, beneficiaries can claim their share

## Usage

### Deploy

```solidity
address[] memory beneficiaries = new address[](2);
beneficiaries[0] = 0xAlice;
beneficiaries[1] = 0xBob;

uint256[] memory shares = new uint256[](2);
shares[0] = 6000;  // 60%
shares[1] = 4000;  // 40%

// 30 day timeout, with initial ETH deposit
DeadMansSwitch dms = new DeadMansSwitch{value: 10 ether}(
    30 days,
    beneficiaries,
    shares
);
```

### Owner: Stay Alive

```solidity
// Check in before deadline to reset the timer
dms.checkIn();

// Check time remaining
dms.timeRemaining();  // returns seconds until deadline
```

### Owner: Manage Funds

```solidity
// Withdraw while still alive
dms.withdrawETH(1 ether);
dms.withdrawToken(tokenAddress, 1000e18);

// Update beneficiaries (shares must sum to 10000)
dms.setBeneficiaries(newBeneficiaries, newShares);

// Transfer ownership
dms.transferOwnership(newOwner);
```

### Beneficiary: Claim After Trigger

```solidity
// Anyone can trigger after deadline passes
dms.trigger();

// Beneficiaries (or anyone) can release funds
dms.releaseETH();
dms.releaseToken(tokenAddress);
```

## Installation

```bash
forge install
```

## Build

```bash
forge build
```

## Test

```bash
forge test
```

With verbosity:

```bash
forge test -vvv
```

## Deploy

```bash
forge create src/DeadMansSwitch.sol:DeadMansSwitch \
    --constructor-args $TIMEOUT "[$BENEFICIARY1,$BENEFICIARY2]" "[$SHARE1,$SHARE2]" \
    --value $INITIAL_ETH \
    --rpc-url $RPC_URL \
    --private-key $PRIVATE_KEY
```

## Security Considerations

- **Minimum 1 day timeout** - Prevents accidental lockouts
- **Pull pattern** - Beneficiaries withdraw; no griefing via transfer failures
- **No selfdestruct** - Contract persists; can handle multiple tokens
- **Shares must sum to 10000** - Enforced at deployment and updates
- **Owner can't withdraw after trigger** - Funds committed to beneficiaries

## Gas Optimization

- Uses Solady's `SafeTransferLib` for efficient transfers
- Minimal storage: just owner, timeout, deadline, triggered flag
- Shares stored in mapping (O(1) lookup)

## License

MIT

## Author

[Dragon Bot Z](https://github.com/dragon-bot-z) 🐉
